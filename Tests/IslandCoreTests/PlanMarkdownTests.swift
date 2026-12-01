import Testing
@testable import IslandCore

@Suite("Plan de Claude Code")
struct PlanMarkdownTests {
    let plan = """
    # Ajouter la météo de vol

    Objectif : montrer le METAR le matin d'un vol.

    ## Étapes
    1. Lire les vols dans **Famille**
    2. Appeler `aviationweather.gov`
       - METAR et TAF
    - Comparer aux minima

    ```swift
    let x = 1
    ```
    ---
    """

    @Test func splitsIntoBlocks() {
        let b = PlanMarkdown.blocks(plan)
        #expect(b[0] == .heading(level: 1, text: "Ajouter la météo de vol"))
        #expect(b[1] == .paragraph("Objectif : montrer le METAR le matin d'un vol."))
        #expect(b[2] == .heading(level: 2, text: "Étapes"))
        #expect(b[3] == .item(marker: "1.", indent: 0, text: "Lire les vols dans **Famille**"))
        #expect(b[4] == .item(marker: "2.", indent: 0, text: "Appeler `aviationweather.gov`"))
        #expect(b[5] == .item(marker: "•", indent: 1, text: "METAR et TAF"))
        #expect(b[6] == .item(marker: "•", indent: 0, text: "Comparer aux minima"))
        #expect(b[7] == .code("let x = 1"))
        #expect(b[8] == .rule)
        #expect(b.count == 9)
    }

    @Test func titleIsTheFirstHeading() {
        #expect(PlanMarkdown.title(plan) == "Ajouter la météo de vol")
        #expect(PlanMarkdown.title("Corriger le bug\n\nDétails") == "Corriger le bug")
        #expect(PlanMarkdown.title("") == "Plan")
    }

    @Test func paragraphLinesAreJoinedAndHashtagsAreNotTitles() {
        let b = PlanMarkdown.blocks("Première ligne\nsuite de la phrase\n\n#tag dans le texte")
        #expect(b == [.paragraph("Première ligne suite de la phrase"), .paragraph("#tag dans le texte")])
    }
}
