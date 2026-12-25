import UIKit
import Vision

/// Emin Dec 25: "Geminiyi unut hələki. Bahadı." Gemini stays in the code but is switched off:
/// food photo and describe-food work on the phone only (Vision + the food catalogue + Apple Intelligence).
/// Flip to true to bring the Gemini paths back (key in Settings → AI).
nonisolated enum GeminiSwitch {
    static let enabled = false
}

/// On-device food recognition for a photo: Apple Vision's built-in image classifier (no network,
/// no key). It returns English labels like "pizza", "salad", "rice"; only food labels are kept,
/// best first. The labels go to Quick Add, which finds them in the food catalogue (and asks
/// Apple Intelligence for anything it can't match) and lets the person fix the portion.
nonisolated enum OnDeviceFoodPhoto {
    struct Guess: Hashable { let label: String; let confidence: Float }

    static func guesses(for image: UIImage, max count: Int = 5) async -> [Guess] {
        guard let cg = image.cgImage else { return [] }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNClassifyImageRequest()
                let handler = VNImageRequestHandler(cgImage: cg, orientation: orientation, options: [:])
                do { try handler.perform([request]) } catch { cont.resume(returning: []); return }
                let obs = (request.results ?? [])
                    .filter { $0.confidence > 0.08 && isFood($0.identifier) }
                    .sorted { $0.confidence > $1.confidence }
                    .prefix(count)
                    .map { Guess(label: readable($0.identifier), confidence: $0.confidence) }
                cont.resume(returning: Array(obs))
            }
        }
    }

    /// Vision identifiers look like "fried_egg" or "ice_cream". Generic words ("food", "meal",
    /// "dish", "cuisine") say nothing about calories, so they're dropped.
    static func isFood(_ id: String) -> Bool {
        let w = id.lowercased()
        if ["food", "meal", "dish", "cuisine", "produce", "dessert", "snack", "baked_goods", "fast_food", "vegetable", "fruit"].contains(w) { return false }
        return foodWords.contains(where: { w == $0 || w.hasPrefix($0 + "_") || w.hasSuffix("_" + $0) })
    }

    static func readable(_ id: String) -> String { id.replacingOccurrences(of: "_", with: " ") }

    private static let foodWords: [String] = [
        "apple", "avocado", "bacon", "bagel", "banana", "bean", "beef", "berry", "biscuit", "blueberry", "bread",
        "broccoli", "brownie", "burger", "burrito", "butter", "cabbage", "cake", "carrot", "cereal", "cheese",
        "cheeseburger", "cherry", "chicken", "chocolate", "cookie", "corn", "croissant", "cucumber", "cupcake",
        "curry", "donut", "doughnut", "dumpling", "egg", "eggplant", "fish", "fries", "grape", "hamburger",
        "hotdog", "hot_dog", "hummus", "ice_cream", "kebab", "lamb", "lemon", "lettuce", "lobster", "mango",
        "meat", "meatball", "melon", "muffin", "mushroom", "noodle", "noodles", "nut", "oatmeal", "olive",
        "omelet", "omelette", "onion", "orange", "pancake", "pasta", "peach", "pear", "pepper", "pie",
        "pineapple", "pizza", "pomegranate", "pork", "porridge", "potato", "pretzel", "pudding", "rice",
        "salad", "salmon", "sandwich", "sausage", "shrimp", "smoothie", "soup", "spaghetti", "steak",
        "strawberry", "sushi", "taco", "tea", "tomato", "tuna", "waffle", "watermelon", "yogurt", "milk",
        "coffee", "juice", "wine", "beer", "lentil", "chickpea", "tofu", "turkey", "ham", "salami",
    ]
}

private extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
