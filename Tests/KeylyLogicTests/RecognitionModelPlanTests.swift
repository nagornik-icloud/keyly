import Testing
@testable import KeylyLogic

/// Which recognition models a method offers and which one really recognises.
///
/// Added after the phantom choice in "Type while speaking": the picker offered the file models with
/// their prices, while the stream always went with another, unpriced model — and a stored
/// `whisper-1` switched live typing off although it never reached the stream.
@Suite("RecognitionModelPlan — что в пикере и что распознаёт")
struct RecognitionModelPlanTests {

    /// The file-path catalog as `TranscriptionModelCatalog.openAIIDs` holds it, default first.
    private let fileModels = ["gpt-4o-mini-transcribe", "gpt-4o-transcribe", "whisper-1"]

    @Test("На лету: в пикере только потоковая модель, она же уходит в поток, что бы ни было сохранено",
          arguments: [nil, "gpt-4o-mini-transcribe", "gpt-4o-transcribe", "whisper-1", "chat-model"])
    func liveUsesTheStreamingModel(stored: String?) {
        let plan = RecognitionModelPlan.plan(for: .cloudLive, stored: stored, fileModels: fileModels)
        #expect(plan.offered == ["gpt-realtime-whisper"])
        #expect(plan.inUse == "gpt-realtime-whisper")
        // One model — nothing to choose: the picker is dimmed and names it.
        #expect(!plan.isChoosable)
    }

    @Test("Целиком и на этом Mac: в пикере файловые модели, распознаёт сохранённая",
          arguments: [VoiceRecognitionMode.cloudBatch, .onDevice])
    func fileMethodsUseTheStoredModel(mode: VoiceRecognitionMode) {
        for model in fileModels {
            let plan = RecognitionModelPlan.plan(for: mode, stored: model, fileModels: fileModels)
            #expect(plan.offered == fileModels)
            #expect(plan.inUse == model)
            #expect(plan.isChoosable)
        }
    }

    @Test("Ничего не сохранено или сохранено чужое (потоковая, чат-модель) — модель по умолчанию",
          arguments: [nil, "gpt-realtime-whisper", "gpt-4o-mini"])
    func unknownStoredFallsBackToDefault(stored: String?) {
        let plan = RecognitionModelPlan.plan(for: .cloudBatch, stored: stored, fileModels: fileModels)
        #expect(plan.inUse == "gpt-4o-mini-transcribe")
    }

    /// The dimmed field shows the price of the model that really recognises — so every model the
    /// plan can put in use must have one.
    @Test("У каждой модели, что может распознавать, есть цена за минуту")
    func everyModelInUseHasAPrice() {
        // The real file catalog (`TranscriptionModelCatalog.openAI`, outside this package);
        // `fileModels` above is plan-logic test data with several models.
        for model in RecognitionModelPlan.streamingOpenAI + ["gpt-transcribe"] {
            #expect(ModelPricing.perMinute(for: model) != nil, "\(model): нет цены за минуту")
        }
        // Model page and pricing table, row "Live transcription": $0.017 (December 2026). The shared
        // format keeps two significant digits, so the screen says $0.017, not a rounded $0.02 (+18%).
        #expect(ModelPricing.perMinute(for: "gpt-realtime-whisper") == "$0.017")
    }

    /// The server refuses `prompt` for the streaming model and the whole live session dies before
    /// the first word — whatever goes into the stream must not get one.
    @Test("Потоковой модели блок сессии уходит без prompt")
    func streamingModelsGetNoPrompt() {
        for model in RecognitionModelPlan.streamingOpenAI {
            let block = RealtimeTranscriptionConfig.transcription(model: model, language: nil)
            #expect(block["prompt"] == nil, "\(model): prompt убьёт сессию")
            #expect(block["model"] as? String == model)
        }
    }

    /// One file model since 13.12.2026 (gpt-transcribe): a saved old model reads as it, and there is
    /// nothing to choose — the picker is dimmed and names the model that works.
    @Test("Одна модель для записи: старая сохранённая читается как новая, выбора нет",
          arguments: [nil, "gpt-4o-mini-transcribe", "gpt-4o-transcribe", "whisper-1"])
    func singleFileModel(stored: String?) {
        let plan = RecognitionModelPlan.plan(for: .cloudBatch, stored: stored, fileModels: ["gpt-transcribe"])
        #expect(plan.inUse == "gpt-transcribe")
        #expect(!plan.isChoosable)
    }
}
