import UIKit

/// Original geometric illustrations drawn by Snapta. No downloaded assets or fonts.
/// Stable IDs keep saves and dismissals consistent across launches and app updates.
@MainActor
enum OfficialStarterDeck {
    static let cards: [PublicCard] = {
        let words: [(String, String, String, String)] = [
            ("円", "えん", "一つの点から同じ距離にある点をつないだ、丸い形。", "形"),
            ("三角形", "さんかくけい", "三本の直線で囲まれた形。", "形"),
            ("正方形", "せいほうけい", "四つの辺の長さが同じで、四つの角が直角の四角形。", "形"),
            ("長方形", "ちょうほうけい", "四つの角がすべて直角の四角形。", "形"),
            ("五角形", "ごかくけい", "五本の直線で囲まれた形。", "形"),
            ("六角形", "ろっかくけい", "六本の直線で囲まれた形。", "形"),
            ("楕円", "だえん", "円を一方向に引き伸ばしたような、細長い丸い形。", "形"),
            ("直線", "ちょくせん", "どこまでもまっすぐに伸びる線。", "形"),
            ("赤", "あか", "熟したトマトや血のような色。", "色"),
            ("青", "あお", "晴れた空や深い海のような色。", "色"),
            ("黄", "き", "レモンや菜の花のような色。", "色"),
            ("緑", "みどり", "草や木の葉のような色。", "色"),
            ("白", "しろ", "雪や牛乳のような色。", "色"),
            ("黒", "くろ", "墨や炭のような色。", "色"),
            ("紫", "むらさき", "赤と青を混ぜたような色。", "色"),
            ("橙", "だいだい", "みかんの皮のような、赤と黄の間の色。", "色"),
            ("太陽", "たいよう", "自ら光と熱を出し、地球を照らす恒星。", "自然"),
            ("月", "つき", "地球の周りを回り、太陽の光を反射して光る天体。", "自然"),
            ("星", "ほし", "夜空に小さな光の点として見える天体。", "自然"),
            ("雲", "くも", "空気中に浮かぶ、小さな水の粒や氷の粒の集まり。", "自然"),
            ("雨", "あめ", "雲から地上へ落ちてくる水のしずく。", "自然"),
            ("雪", "ゆき", "雲の中でできた氷の結晶が、地上へ降ってくるもの。", "自然"),
            ("山", "やま", "周りの土地より高く盛り上がった地形。", "自然"),
            ("川", "かわ", "地表の水が集まり、低い方へ流れる水の道。", "自然"),
            ("木", "き", "硬い幹を持ち、長い年月にわたって育つ植物。", "植物"),
            ("葉", "は", "植物が主に光合成を行う、ふつう平たい部分。", "植物"),
            ("花", "はな", "種子植物で、実や種を作るための器官。", "植物"),
            ("種", "たね", "発芽して新しい植物になるもと。", "植物"),
            ("芽", "め", "植物の茎や葉、花になる、まだ育ち始めの部分。", "植物"),
            ("根", "ね", "植物を支え、主に水や養分を吸収する部分。", "植物"),
            ("幹", "みき", "木の中心となって枝や葉を支える太い茎。", "植物"),
            ("枝", "えだ", "植物の幹や茎から分かれて伸びる部分。", "植物")
        ]
        return words.enumerated().map { index, word in
            let id = UUID(uuidString: String(format: "53544152-5441-4000-8000-%012d", index + 1))!
            let entry = KarutaEntry(id: id, word: word.0, reading: word.1, imageTitle: "Snaptaオリジナルイラスト", symbol: "", imageData: illustration(index).pngData(), meaning: word.2, category: word.3)
            return PublicCard(entry: entry, creator: "Snapta公式", language: "日本語", createdAt: Date(timeIntervalSince1970: 0), saves: 0, allowsRemix: true)
        }
    }()

    @MainActor static func illustration(_ index: Int) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300)).image { renderer in
            let context = renderer.cgContext
            UIColor(red: 0.97, green: 0.96, blue: 0.92, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
            let navy = UIColor(red: 0.16, green: 0.27, blue: 0.36, alpha: 1)
            navy.setStroke(); navy.setFill(); context.setLineWidth(7)
            if index < 8 {
                let path = UIBezierPath()
                if index == 0 || index == 6 { path.append(UIBezierPath(ovalIn: CGRect(x: 90, y: index == 6 ? 100 : 40, width: 220, height: index == 6 ? 100 : 220))) }
                else if index == 2 || index == 3 { path.append(UIBezierPath(rect: CGRect(x: 90, y: 60, width: 220, height: index == 2 ? 220 : 140))) }
                else if index == 7 { path.move(to: CGPoint(x: 40, y: 230)); path.addLine(to: CGPoint(x: 360, y: 70)) }
                else {
                    let count = index == 1 ? 3 : index + 1
                    for vertex in 0..<count {
                        let angle = Double(vertex) * 2 * .pi / Double(count) - .pi / 2
                        let point = CGPoint(x: 200 + cos(angle) * 110, y: 150 + sin(angle) * 110)
                        if vertex == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                    path.close()
                }
                path.lineWidth = 7; path.stroke()
            } else if index < 16 {
                let colors: [UIColor] = [.systemRed, .systemBlue, .systemYellow, .systemGreen, .white, .black, .systemPurple, .systemOrange]
                colors[index - 8].setFill()
                let path = UIBezierPath(ovalIn: CGRect(x: 90, y: 40, width: 220, height: 220)); path.fill(); path.lineWidth = 2; path.stroke()
            } else if index < 24 {
                if index <= 18 {
                    UIColor(red: 0.85, green: 0.65, blue: 0.26, alpha: 1).setFill()
                    if index != 18 { UIBezierPath(ovalIn: CGRect(x: 120, y: 60, width: 160, height: 160)).fill() }
                    if index == 17 {
                        UIColor(red: 0.97, green: 0.96, blue: 0.92, alpha: 1).setFill()
                        UIBezierPath(ovalIn: CGRect(x: 160, y: 35, width: 160, height: 160)).fill()
                    }
                    if index == 18 {
                        let star = UIBezierPath()
                        for vertex in 0..<10 {
                            let angle = Double(vertex) * .pi / 5 - .pi / 2
                            let radius = vertex.isMultiple(of: 2) ? 110.0 : 45.0
                            let point = CGPoint(x: 200 + cos(angle) * radius, y: 150 + sin(angle) * radius)
                            if vertex == 0 { star.move(to: point) } else { star.addLine(to: point) }
                        }
                        star.close(); navy.setFill(); star.fill()
                    }
                } else if index == 22 {
                    let path = UIBezierPath(); path.move(to: CGPoint(x: 45, y: 250)); path.addLine(to: CGPoint(x: 200, y: 40)); path.addLine(to: CGPoint(x: 355, y: 250)); path.close(); path.fill()
                } else if index == 23 {
                    let path = UIBezierPath(); path.move(to: CGPoint(x: 240, y: 20)); path.addCurve(to: CGPoint(x: 150, y: 280), controlPoint1: CGPoint(x: 80, y: 100), controlPoint2: CGPoint(x: 330, y: 170)); path.lineWidth = 45; path.stroke()
                } else {
                    for x in [135, 195, 255] { UIBezierPath(ovalIn: CGRect(x: x - 40, y: 65, width: 100, height: 85)).fill() }
                    if index > 19 {
                        for x in [140, 200, 260] {
                            let path = UIBezierPath(); path.move(to: CGPoint(x: x, y: 190)); path.addLine(to: CGPoint(x: x - 15, y: 235)); path.lineWidth = 5; path.stroke()
                            if index == 21 { let cross = UIBezierPath(); cross.move(to: CGPoint(x: x - 25, y: 210)); cross.addLine(to: CGPoint(x: x + 10, y: 215)); cross.lineWidth = 5; cross.stroke() }
                        }
                    }
                }
            } else {
                let stem = UIBezierPath(); stem.move(to: CGPoint(x: 200, y: 270)); stem.addLine(to: CGPoint(x: 200, y: 110)); stem.lineWidth = index == 30 ? 35 : 9; if index != 27 { stem.stroke() }
                UIColor(red: 0.45, green: 0.52, blue: 0.35, alpha: 1).setFill()
                if index == 27 { UIBezierPath(ovalIn: CGRect(x: 155, y: 110, width: 90, height: 60)).fill() }
                else if index == 26 {
                    UIColor(red: 0.73, green: 0.29, blue: 0.24, alpha: 1).setFill()
                    for angle in 0..<6 { let a = Double(angle) * .pi / 3; UIBezierPath(ovalIn: CGRect(x: 175 + cos(a) * 45, y: 75 + sin(a) * 45, width: 50, height: 50)).fill() }
                } else if index == 29 || index == 31 {
                    for direction in [-1.0, 1.0] { let path = UIBezierPath(); path.move(to: CGPoint(x: 200, y: 170)); path.addLine(to: CGPoint(x: 200 + direction * 80, y: index == 29 ? 260 : 90)); path.lineWidth = 9; path.stroke() }
                } else if index != 30 {
                    UIBezierPath(ovalIn: CGRect(x: 100, y: 70, width: index == 25 ? 190 : 110, height: 80)).fill()
                    if index != 25 { UIBezierPath(ovalIn: CGRect(x: 200, y: 120, width: 100, height: 70)).fill() }
                }
            }
        }
    }
}
