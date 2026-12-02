import Testing
@testable import IslandCore

@Suite("Premier lancement")
struct OnboardingTests {
    @Test func essentialsAskOnlyWhatTheyNeed() {
        #expect(Onboarding.steps(for: Onboarding.essentials) == [
            .welcome, .features, .permission(.calendar), .permission(.reminders), .permission(.accessibility),
            .permission(.focus), .done,
        ])
    }

    @Test func fewerFeaturesFewerPermissions() {
        #expect(Onboarding.permissions(for: [.music, .shelf]) == [.focus])
        // L'ajout rapide écrit dans Rappels : il demande Rappels même sans les rappels du jour.
        #expect(Onboarding.permissions(for: [.quickAdd]) == [.reminders, .focus])
        #expect(Onboarding.steps(for: []) == [.welcome, .features, .permission(.focus), .done])
        // Claude Code coché : une étape pour le connecter, avant la fin.
        #expect(Onboarding.steps(for: [.claude]) == [.welcome, .features, .permission(.focus), .claudeCode, .done])
    }

    @Test func essentialsAreASubset() {
        #expect(Onboarding.essentials.isSubset(of: Set(Onboarding.Feature.allCases)))
        #expect(!Onboarding.essentials.contains(.claude))
    }
}
