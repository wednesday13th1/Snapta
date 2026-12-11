import Foundation
import CreateML
import NaturalLanguage

// Explicit partitions are produced by prepare_dataset.py; never resplit by row here.
let args = CommandLine.arguments
 guard args.count == 3 else { fatalError("Usage: swift train_category.swift SPLIT_DIRECTORY MODEL_OUTPUT.mlmodel") }
let root = URL(fileURLWithPath: args[1], isDirectory: true)
struct Row: Decodable { let text: String; let label: String }
func read(_ name: String) throws -> [String: [String]] {
    let rows = try JSONDecoder().decode([Row].self, from: Data(contentsOf: root.appendingPathComponent(name + ".json")))
    return Dictionary(grouping: rows, by: \.label).mapValues { $0.map(\.text) }
}
let train = try read("train"), validation = try read("validation"), test = try read("test")
let parameters = MLTextClassifier.ModelParameters(validation: .dictionary(validation), algorithm: .maxEnt(revision: 1), language: .japanese)
let model = try MLTextClassifier(trainingData: train, parameters: parameters)
let evaluation = model.evaluation(on: test)
try model.write(to: URL(fileURLWithPath: args[2]), metadata: MLModelMetadata(author: "Snapta", shortDescription: "Experimental category classifier; 20 unverified seed rows. Not production validated.", version: "seed-1"))
let report = "EXPERIMENTAL SEED MODEL\nTraining: \(model.trainingMetrics)\nValidation: \(model.validationMetrics)\nHeld-out test: \(evaluation)\nDo not report seed accuracy as production accuracy.\n"
try report.write(to: root.appendingPathComponent("category-evaluation.txt"), atomically: true, encoding: .utf8)
print(report)
