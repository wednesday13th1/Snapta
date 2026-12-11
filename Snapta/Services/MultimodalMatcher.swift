import Foundation
import CoreML
import UIKit
import CryptoKit

/// Called only by KarutaGenerationService's actor. Image and text vectors MUST share this modelID.
/// Does not search for or download images. No automatic decisions without a validated calibration file.
final class MultimodalMatcher {
    static let shared = MultimodalMatcher()
    struct Manifest: Codable {
        var modelID: String
        var imageModel: String
        var inputName: String
        var outputName: String
        var width: Int
        var height: Int
        var dimension: Int
        var dictionarySHA256: String
        var vectors: [String: [Double]]
        var calibration: Calibration?
    }
    struct Calibration: Codable {
        var modelID: String
        var validationSamples: Int
        var medium: Double
        var high: Double
    }
    private var attemptedLoad = false
    private var manifest: Manifest?
    private var model: MLModel?
    private var imageCache: [String: [Double]] = [:]

    private func load() {
        guard !attemptedLoad else { return }; attemptedLoad = true
        guard let url = Bundle.main.url(forResource: "multimodal-index", withExtension: "json"),
              let data = try? Data(contentsOf: url), let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
              manifest.width > 0, manifest.height == manifest.width, manifest.dimension > 0,
              manifest.vectors.values.allSatisfy({ $0.count == manifest.dimension && $0.allSatisfy(\.isFinite) }),
              DictionarySearchIndex.packagedDigest == manifest.dictionarySHA256,
              let modelURL = Bundle.main.url(forResource: manifest.imageModel, withExtension: "mlmodelc"),
              let model = try? MLModel(contentsOf: modelURL),
              (model.modelDescription.metadata[.creatorDefinedKey] as? [String: String])?["snapta.modelID"] == manifest.modelID else { return }
        self.manifest = manifest; self.model = model
    }

    func assess(image: Data, wordID: String) throws -> PhotoAssessment? {
        load()
        guard let manifest, let model, let textVector = manifest.vectors[wordID] else { return nil }
        let hash = SHA256.hash(data: image).description
        let vector: [Double]
        if let cached = imageCache[hash] { vector = cached }
        else {
            guard let image = UIImage(data: image) else { return nil }
            let size = CGSize(width: manifest.width, height: manifest.height)
            // Conversion contract exports an image input scaled to [0,1]; normalization lives in the model.
            let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
            let normalized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                let side = min(image.size.width, image.size.height)
                let scale = size.width / side
                image.draw(in: CGRect(x: (size.width - image.size.width * scale) / 2,
                                      y: (size.height - image.size.height * scale) / 2,
                                      width: image.size.width * scale, height: image.size.height * scale))
            }
            guard let cgImage = normalized.cgImage else { return nil }
            let value = try MLFeatureValue(cgImage: cgImage, pixelsWide: manifest.width, pixelsHigh: manifest.height, pixelFormatType: kCVPixelFormatType_32BGRA, options: nil)
            let output = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: [manifest.inputName: value]))
            guard let array = output.featureValue(for: manifest.outputName)?.multiArrayValue,
                  array.count == manifest.dimension else { return nil }
            vector = (0..<array.count).map { array[$0].doubleValue }
            if imageCache.count > 16 { imageCache.removeAll() }
            imageCache[hash] = vector
        }
        guard let similarity = KarutaGenerationService.cosine(vector, textVector) else { return nil }
        guard let calibration = manifest.calibration, calibration.modelID == manifest.modelID,
              calibration.validationSamples > 0, calibration.medium.isFinite, calibration.high.isFinite,
              calibration.medium >= -1, calibration.high <= 1, calibration.medium < calibration.high else {
            return PhotoAssessment(method: "マルチモーダル照合（判定しきい値未検証）", modelID: manifest.modelID, similarity: similarity,
                                   tier: .candidate, message: "画像候補です。意味に合うか確認してください。自動設定は無効です。")
        }
        let tier: PhotoAssessment.Tier = similarity >= calibration.high ? .automatic : similarity >= calibration.medium ? .candidate : .discovery
        return PhotoAssessment(method: "マルチモーダル照合", modelID: manifest.modelID, similarity: similarity, tier: tier,
                               message: tier == .discovery ? "関連性が低めです。別の写真も試せます。この写真を選ぶこともできます。" : "ことばの意味に合う画像か確認してください。")
    }
}
