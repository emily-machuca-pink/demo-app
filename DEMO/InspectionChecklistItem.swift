
import Foundation
import AVFAudio
struct InspectionChecklistItem {
    let id: String
    let title: String
    let description: String?
    let detection: DetectionRule
    let isRequired: Bool
}


enum DetectionRule {
    case keywords([String])
    case entity(EntityType)
    case semantic(SemanticRule)
}


enum EntityType {
    case mileage
    case vin
    case date
    case money
    case percentage
}
