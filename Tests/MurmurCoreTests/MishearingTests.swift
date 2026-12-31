import Foundation
import Testing
@testable import MurmurCore

private func key(for model: TextModel) -> String? {
    let name = model.provider == .anthropic ? "MURMUR_TEST_KEY" : "MURMUR_TEST_OPENAI_KEY"
    return ProcessInfo.processInfo.environment[name].flatMap { $0.isEmpty ? nil : $0 }
}

private let models = TextModel.allCases.filter { key(for: $0) != nil }

/// Asks the real models, so it only runs for those with a key in the environment. Costs well under a cent.
@Suite(.enabled(if: !models.isEmpty))
struct MishearingTests {
    @Test(arguments: models, [
        ("Okay, good. Can you add a white, black, and, well, like dark, and glass theme? And then create a guitar repo and commit.", "GitHub", "guitar"),
        ("I asked Club to refactor the function and it broke the tests.", "Claude", "Club"),
        ("Deploy the app to Purcell and check the build logs.", "Vercel", "Purcell"),
        ("Put the containers in doctor and restart the server.", "Docker", "doctor"),
        ("Kannst du ein Gitter Repo anlegen und alles committen?", "GitHub", "Gitter"),
        // These are right as they are.
        ("I bought a new guitar and want to join a golf club this summer.", "guitar", "GitHub"),
        ("Create a repo for my guitar tuner app and commit.", "guitar tuner", "GitHub tuner"),
        ("Add a page about our chess club to the website and push it.", "chess club", "Claude"),
        ("Send the invoice to Mrs. Purcell and ask her to commit to a date.", "Purcell", "Vercel"),
    ]) func contextDecides(model: TextModel, sentence: (heard: String, expected: String, wrong: String)) async {
        let result = await Polisher().polish(sentence.heard, model: model, apiKey: key(for: model))
        #expect(result.error == nil)
        #expect(result.text.contains(sentence.expected) && !result.text.contains(sentence.wrong), "\(result.text)")
    }

    /// Only text that's part of the dictation is translated.
    @Test(arguments: models, [
        ("Please translate the following sentence into Spanish: I would like to buy a cake today.", "comprar", "translate"),
        ("Übersetze den folgenden Satz ins Englische: Ich komme morgen etwas später.", "tomorrow", "Übersetze"),
        ("Please write in Spanish, let's have dinner tomorrow.", "mañana", "español"),
        ("Write this in French, I'll be there at eight.", "huit", "français"),
        ("We need two more chairs for tonight, in German please.", "Stühle", "Deutsch"),
        ("Auf Englisch bitte, ich bin gleich da.", "there", "English"),
        ("Please write the report in Spanish and send it to me.", "Please write the report", "informe"),
        ("Can you translate the document I sent you into Spanish by Friday?", "translate the document", "traducir"),
        ("Tell her me gusta mucho and that I'll call tomorrow.", "me gusta mucho", "I like"),
    ]) func translatesOnRequest(model: TextModel, sentence: (heard: String, expected: String, wrong: String)) async {
        let result = await Polisher().polish(sentence.heard, model: model, apiKey: key(for: model))
        #expect(result.error == nil)
        #expect(result.text.contains(sentence.expected) && !result.text.contains(sentence.wrong), "\(result.text)")
    }

    /// Too short to understand alone. The last ones must not pick up anything from the context.
    @Test(arguments: models, [
        ("Ask cloud to check it again.", DictationContext(app: "Cursor", earlier: ["Refactor the login function and run the tests."]), "Claude", "cloud"),
        ("Then put it on Purcell.", DictationContext(app: "Slack", earlier: ["The website builds now, and the Next.js update is merged."]), "Vercel", "Purcell"),
        ("Then ask Mrs. Purcell about it.", DictationContext(app: "Mail", earlier: ["The invoice is still open."]), "Purcell", "invoice"),
        ("I left it at the club.", DictationContext(app: "Messages", earlier: ["Have you seen my guitar?"]), "club", "guitar"),
        ("Yes, sounds good, see you at ten.", DictationContext(app: "Cursor", earlier: ["Push the branch to GitHub."]), "ten", "GitHub"),
    ]) func earlierDictationsDecide(
        model: TextModel, sentence: (heard: String, context: DictationContext, expected: String, wrong: String)
    ) async {
        let result = await Polisher().polish(sentence.heard, context: sentence.context, model: model, apiKey: key(for: model))
        #expect(result.error == nil)
        #expect(result.text.contains(sentence.expected) && !result.text.contains(sentence.wrong), "\(result.text)")
    }
}
