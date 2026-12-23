import AppKit

enum ItemCheckStyle {
    static let panelBackground = NSColor(calibratedRed: 0.075, green: 0.068, blue: 0.058, alpha: 0.97)
    static let cardBackground = NSColor(calibratedRed: 0.102, green: 0.094, blue: 0.080, alpha: 1)
    static let border = NSColor(calibratedRed: 0.86, green: 0.78, blue: 0.62, alpha: 0.16)
    static let gold = NSColor(calibratedRed: 0.84, green: 0.70, blue: 0.40, alpha: 1)
    static let goldSoft = NSColor(calibratedRed: 0.78, green: 0.66, blue: 0.42, alpha: 1)
    static let text = NSColor(calibratedRed: 0.91, green: 0.88, blue: 0.82, alpha: 1)
    static let muted = NSColor(calibratedRed: 0.58, green: 0.54, blue: 0.48, alpha: 1)
    static let faint = NSColor(calibratedRed: 0.46, green: 0.43, blue: 0.38, alpha: 1)
    static let positive = NSColor(calibratedRed: 0.56, green: 0.72, blue: 0.46, alpha: 1)
    static let negative = NSColor(calibratedRed: 0.74, green: 0.46, blue: 0.42, alpha: 1)
    static let badgeFill = NSColor(calibratedRed: 0.20, green: 0.18, blue: 0.12, alpha: 1)

    static func serif(_ size: CGFloat, weight: NSFont.Weight = .semibold) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.serif) else { return base }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    static func label(_ text: String, font: NSFont, color: NSColor, wrap: Bool = false) -> NSTextField {
        let field = wrap ? NSTextField(wrappingLabelWithString: text) : NSTextField(labelWithString: text)
        field.font = font
        field.textColor = color
        field.drawsBackground = false
        field.isBezeled = false
        field.isEditable = false
        field.isSelectable = false
        field.lineBreakMode = wrap ? .byWordWrapping : .byTruncatingTail
        return field
    }

    static func tracked(_ text: String) -> NSAttributedString {
        NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
                .foregroundColor: faint,
                .kern: 1.1,
            ]
        )
    }

    static func format(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(format: "%g", value)
    }

    static func categoryTitle(_ category: String?) -> String? {
        guard let category, !category.isEmpty else { return nil }
        let titles = [
            "Currency": "通貨",
            "Ring": "戒指",
            "Amulet": "項鍊",
            "Belt": "腰帶",
            "One Hand Mace": "單手錘",
            "Body Armour": "胸甲",
            "Boots": "鞋子",
            "Gloves": "手套",
            "Helmet": "頭部",
            "Jewel": "珠寶",
            "Waystone": "換界石",
            "Map": "地圖",
        ]
        return titles[category] ?? category
    }

    static func rarityTitle(_ rarity: String?) -> String {
        switch rarity {
        case "Normal": return UIStrings.text(.rarityNormal)
        case "Magic": return UIStrings.text(.rarityMagic)
        case "Rare": return UIStrings.text(.rarityRare)
        case "Unique": return UIStrings.text(.rarityUnique)
        case "Currency": return UIStrings.text(.rarityCurrency)
        case "Divination Card": return UIStrings.text(.rarityCard)
        case "Gem": return UIStrings.text(.rarityGem)
        default: return rarity ?? UIStrings.text(.rarityItem)
        }
    }

    static func modifierKind(_ modifier: ParsedModifierLine) -> String {
        let type: String
        switch modifier.type {
        case "implicit": type = UIStrings.text(.kindImplicit)
        case "rune", "added-rune": type = UIStrings.text(.kindRune)
        case "crafted": type = UIStrings.text(.kindCrafted)
        case "fractured": type = UIStrings.text(.kindFractured)
        case "desecrated": type = UIStrings.text(.kindDesecrated)
        case "enchant": type = UIStrings.text(.kindEnchant)
        case "explicit":
            switch modifier.generation {
            case "prefix": type = UIStrings.text(.kindPrefix)
            case "suffix": type = UIStrings.text(.kindSuffix)
            default: type = UIStrings.text(.kindModifier)
            }
        default:
            type = modifier.type
        }
        var parts = [type]
        if let name = modifier.name, !name.isEmpty { parts.append(name) }
        if let tier = modifier.tier { parts.append("T\(tier)") }
        return parts.joined(separator: " · ")
    }

    static func tierLabel(_ modifier: ParsedModifierLine) -> String {
        let tier = modifier.tier.map(String.init) ?? ""
        switch modifier.generation {
        case "prefix":
            return tier.isEmpty ? "P" : "P\(tier)"
        case "suffix":
            return tier.isEmpty ? "S" : "S\(tier)"
        default:
            if modifier.type == "implicit" {
                return tier.isEmpty ? UIStrings.text(.markImplicit) : "T\(tier)"
            }
            if modifier.type == "rune" || modifier.type == "added-rune" {
                return UIStrings.text(.markRune)
            }
            return tier.isEmpty ? "" : "T\(tier)"
        }
    }

    static func statText(_ stat: ParsedStatLine) -> String {
        guard let roll = stat.roll, !roll.parts.isEmpty else { return stat.matcher }
        var text = stat.matcher
        for part in roll.parts {
            guard let range = text.range(of: "#") else { break }
            text.replaceSubrange(range, with: format(displayValue(part.value, matcher: stat.matcher)))
        }
        return text
    }

    static func rangeText(_ roll: ParsedRoll, matcher: String = "") -> String? {
        guard roll.hasRange else { return nil }
        let pieces = roll.parts.compactMap { part -> String? in
            guard let min = part.min, let max = part.max else { return nil }
            let low = displayValue(min, matcher: matcher)
            let high = displayValue(max, matcher: matcher)
            return "\(format(Swift.min(low, high)))-\(format(Swift.max(low, high)))"
        }
        guard !pieces.isEmpty else { return nil }
        return pieces.joined(separator: " / ")
    }

    static func displayValue(_ value: Double, matcher: String) -> Double {
        if value < 0, matcher.contains("減少") || matcher.localizedCaseInsensitiveContains("reduced") {
            return abs(value)
        }
        return value
    }

    static func valueColor(_ roll: ParsedRoll?) -> NSColor {
        guard let roll else { return text }
        if roll.value < 0 { return text }
        if roll.value > 0 { return positive }
        return text
    }
}
