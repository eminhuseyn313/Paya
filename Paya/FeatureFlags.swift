import Foundation

/// Release feature switches.
///
/// externalAI = true (Daily health consultant release). Safe to be on because:
///  - every AI door asks first: `.aiConsentDialog` (AIHealthBrief, SessionAdvisorCard,
///    ProgramAIReview, AIFoodImport, AskPayaView) or the Daily consultant explainer,
///  - SupabaseClient.askCoach and AIService / GeminiFoodService refuse to send without the
///    stored consent (`hasConsentedToExternalAI`),
///  - the privacy policy (website + docs, identical), the terms and the in-app legal text
///    describe the AI features including the Daily health consultant.
/// To switch all external AI off again, set this to false.
enum FeatureFlags {
    static let externalAI = true
}
