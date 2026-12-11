import Foundation

enum NutrientFoodSources {

    struct Source {
        let food: String
        let emoji: String
        let portion: String
        let amount: String
    }

    static func sources(for nutrientId: String) -> [Source] {
        switch nutrientId {
        case "iron":
            return [
                Source(food: Tr.t("Red meat (beef)"), emoji: "🥩", portion: Tr.t("100g cooked"), amount: "3.5mg"),
                Source(food: Tr.t("Lentils"), emoji: "🫘", portion: Tr.t("1 cup cooked"), amount: "6.6mg"),
                Source(food: Tr.t("Spinach"), emoji: "🥬", portion: Tr.t("1 cup cooked"), amount: "6.4mg"),
                Source(food: Tr.t("Dark chocolate (70%+)"), emoji: "🍫", portion: Tr.t("30g"), amount: "3.4mg"),
            ]
        case "calcium":
            return [
                Source(food: Tr.t("Milk"), emoji: "🥛", portion: Tr.t("250ml"), amount: "300mg"),
                Source(food: Tr.t("Greek yogurt"), emoji: "🫙", portion: Tr.t("200g"), amount: "200mg"),
                Source(food: Tr.t("Sardines (canned)"), emoji: "🐟", portion: Tr.t("100g"), amount: "382mg"),
                Source(food: Tr.t("Broccoli"), emoji: "🥦", portion: Tr.t("1 cup cooked"), amount: "62mg"),
            ]
        case "magnesium":
            return [
                Source(food: Tr.t("Pumpkin seeds"), emoji: "🎃", portion: Tr.t("30g"), amount: "156mg"),
                Source(food: Tr.t("Almonds"), emoji: "🥜", portion: Tr.t("30g"), amount: "80mg"),
                Source(food: Tr.t("Dark chocolate (70%+)"), emoji: "🍫", portion: Tr.t("30g"), amount: "65mg"),
                Source(food: Tr.t("Avocado"), emoji: "🥑", portion: Tr.t("1 medium"), amount: "58mg"),
            ]
        case "zinc":
            return [
                Source(food: Tr.t("Oysters"), emoji: "🦪", portion: Tr.t("6 medium"), amount: "32mg"),
                Source(food: Tr.t("Beef"), emoji: "🥩", portion: Tr.t("100g cooked"), amount: "5.4mg"),
                Source(food: Tr.t("Pumpkin seeds"), emoji: "🎃", portion: Tr.t("30g"), amount: "2.2mg"),
                Source(food: Tr.t("Chickpeas"), emoji: "🫘", portion: Tr.t("1 cup cooked"), amount: "2.5mg"),
            ]
        case "vitamin_d":
            return [
                Source(food: Tr.t("Salmon"), emoji: "🐟", portion: Tr.t("100g"), amount: "11mcg"),
                Source(food: Tr.t("Eggs"), emoji: "🥚", portion: Tr.t("2 large"), amount: "2mcg"),
                Source(food: Tr.t("Fortified milk"), emoji: "🥛", portion: Tr.t("250ml"), amount: "3mcg"),
            ]
        case "potassium":
            return [
                Source(food: Tr.t("Banana"), emoji: "🍌", portion: Tr.t("1 medium"), amount: "422mg"),
                Source(food: Tr.t("Sweet potato"), emoji: "🍠", portion: Tr.t("1 medium"), amount: "541mg"),
                Source(food: Tr.t("Salmon"), emoji: "🐟", portion: Tr.t("100g"), amount: "363mg"),
                Source(food: Tr.t("Avocado"), emoji: "🥑", portion: Tr.t("1 medium"), amount: "485mg"),
            ]
        case "vitamin_c":
            return [
                Source(food: Tr.t("Red bell pepper"), emoji: "🫑", portion: Tr.t("1 medium"), amount: "152mg"),
                Source(food: Tr.t("Orange"), emoji: "🍊", portion: Tr.t("1 medium"), amount: "70mg"),
                Source(food: Tr.t("Kiwi"), emoji: "🥝", portion: Tr.t("1 medium"), amount: "64mg"),
                Source(food: Tr.t("Strawberries"), emoji: "🍓", portion: Tr.t("1 cup"), amount: "89mg"),
            ]
        case "fiber":
            return [
                Source(food: Tr.t("Lentils"), emoji: "🫘", portion: Tr.t("1 cup cooked"), amount: "15.6g"),
                Source(food: Tr.t("Oats"), emoji: "🌾", portion: Tr.t("1 cup cooked"), amount: "4g"),
                Source(food: Tr.t("Avocado"), emoji: "🥑", portion: Tr.t("1 medium"), amount: "10g"),
                Source(food: Tr.t("Raspberries"), emoji: "🫐", portion: Tr.t("1 cup"), amount: "8g"),
            ]
        case "sodium":
            return []
        default:
            return []
        }
    }
}
