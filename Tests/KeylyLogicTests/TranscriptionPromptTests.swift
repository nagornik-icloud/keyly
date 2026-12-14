import Testing
@testable import KeylyLogic

/// Speech recognition prompt and its protection against interpretation.
///
/// Added after a bug: when dictating via OpenAI, the model sometimes
/// does not transcribe speech verbatim but "answers" it: an answer arrives instead of the text.
/// Cause: gpt-4o-*-transcribe and Gemini are instruction-following, and without an explicit ban
/// they execute a spoken command. This pins the invariant: an instruction-following
/// model gets the "transcription only" ban, while whisper-1 (pure ASR) does not; otherwise
/// the extra text leaks into its output.
struct TranscriptionPromptTests {

    /// Default OpenAI recognition model. Break the invariant and the bug returns.
    private let defaultModel = "gpt-4o-mini-transcribe"

    @Test("instruction-following модель распознаётся как таковая, whisper-1 — нет")
    func classifiesModels() {
        #expect(TranscriptionPrompt.interpretsInstructions("gpt-4o-mini-transcribe"))
        #expect(TranscriptionPrompt.interpretsInstructions("gpt-4o-transcribe"))
        #expect(TranscriptionPrompt.interpretsInstructions("gemini-2.5-flash"))
        #expect(!TranscriptionPrompt.interpretsInstructions("whisper-1"))
    }

    /// Core of the fix: the default model's prompt has an explicit ban on answering/executing.
    @Test("Дефолтная модель получает запрет интерпретации")
    func defaultModelForbidsAnswering() {
        let prompt = TranscriptionPrompt.text(forModel: defaultModel, language: nil)
        #expect(prompt.contains("Не отвечай"), "нет запрета отвечать на вопросы")
        #expect(prompt.contains("не выполняй"), "нет запрета выполнять команды")
    }

    @Test("gpt-4o-transcribe тоже удержан")
    func fullModelForbidsAnswering() {
        #expect(TranscriptionPrompt.text(forModel: "gpt-4o-transcribe", language: nil).contains("Не отвечай"))
    }

    @Test("Gemini — instruction-following, запрет обязателен")
    func geminiForbidsAnswering() {
        #expect(TranscriptionPrompt.text(forModel: "gemini-2.5-flash", language: nil).contains("Не отвечай"))
    }

    /// whisper-1 ignores instructions, and extra text in the prompt leaks into the output,
    /// so it gets NO ban, only biasing.
    @Test("whisper-1 получает только биасинг, без инструкции")
    func whisperGetsBiasingOnly() {
        let prompt = TranscriptionPrompt.text(forModel: "whisper-1", language: nil)
        #expect(!prompt.contains("Не отвечай"), "whisper-1 не должен получать инструкцию")
        #expect(prompt == TranscriptionPrompt.biasing(language: nil))
    }

    /// Biasing context (language) goes to everyone without exception: it is about recognition accuracy.
    @Test("Язык-контекст присутствует у всех моделей")
    func biasingContextEverywhere() {
        for model in ["gpt-4o-mini-transcribe", "gpt-4o-transcribe", "whisper-1", "gemini-2.5-flash"] {
            #expect(TranscriptionPrompt.text(forModel: model, language: nil).contains("русском"),
                    "\(model): пропал биасинг-контекст языка")
        }
    }

    /// A CLASS, not a single case. The check used the EXACT name `whisper-1`, so any
    /// other whisper model was treated as instruction-following. Streaming recognition runs
    /// on `gpt-realtime-whisper`: it would get an instruction it cannot follow,
    /// yet that TEXT can leak into its output, i.e. into the user's field under the cursor.
    @Test("whisper опознаётся по семейству, а не по имени одного экземпляра")
    func whisperFamilyRecognised() {
        for model in ["whisper-1", "gpt-realtime-whisper", "whisper-large-v3", "WHISPER-1"] {
            #expect(!TranscriptionPrompt.interpretsInstructions(model),
                    "\(model): whisper принята за instruction-following — инструкция протечёт в текст")
            #expect(TranscriptionPrompt.text(forModel: model, language: nil) == TranscriptionPrompt.biasing(language: nil),
                    "\(model): whisper получила инструкцию вместо одного биасинга")
        }
    }

    /// And conversely: models that DO follow instructions must get the ban.
    @Test("Instruction-following модели по-прежнему получают запрет")
    func instructionFollowingStillGuarded() {
        for model in ["gpt-4o-transcribe", "gpt-4o-mini-transcribe", "gemini-2.5-flash"] {
            #expect(TranscriptionPrompt.interpretsInstructions(model))
            #expect(TranscriptionPrompt.text(forModel: model, language: nil).contains("Не отвечай"), "\(model): нет запрета")
        }
    }

    /// Symptom: "live recognition doesn't work". The server rejected session.update
    /// because of the `prompt` field ("The 'prompt' parameter is not supported for this model"),
    /// and every live dictation silently became a file one. Checked on the live API: without the
    /// field the stream gives words while the person speaks.
    @Test("Потоковой модели поле prompt не уходит — иначе сервер рвёт печать на лету")
    func realtimeWhisperGetsNoPrompt() {
        let block = RealtimeTranscriptionConfig.transcription(model: "gpt-realtime-whisper", language: "ru")
        #expect(block["prompt"] == nil, "сервер отвечает ошибкой на prompt для gpt-realtime-whisper")
        #expect(block["model"] as? String == "gpt-realtime-whisper")
        #expect(block["language"] as? String == "ru")
        #expect(!TranscriptionPrompt.acceptsPrompt("gpt-realtime-whisper"))
        #expect(TranscriptionPrompt.acceptsPrompt("whisper-1"), "файловый whisper-1 подсказку принимает")
        #expect(TranscriptionPrompt.acceptsPrompt("gpt-4o-mini-transcribe"))
    }

    /// "Dictation language" used to reach only the live stream: the file path and Gemini got
    /// "the audio is in Russian" whatever was chosen, so "English" changed nothing.
    @Test("Язык диктовки доходит до подсказки: English — английская, Русский — русская, Авто — обе")
    func biasingFollowsLanguage() {
        for model in ["gpt-4o-mini-transcribe", "whisper-1", "gemini-2.5-flash"] {
            let en = TranscriptionPrompt.text(forModel: model, language: "en")
            #expect(en.contains("The audio is in English"), "\(model): английской подсказки нет")
            #expect(!en.contains("Аудио на русском"), "\(model): English объявлен русским")
            #expect(TranscriptionPrompt.text(forModel: model, language: "ru").contains("Аудио на русском языке."))
            let auto = TranscriptionPrompt.text(forModel: model, language: nil)
            #expect(auto.contains("русском или английском"), "\(model): «Авто (ru + en)» объявлен одним языком")
        }
        // The ban on answering stays in every language for a model that follows instructions.
        #expect(TranscriptionPrompt.text(forModel: "gpt-4o-mini-transcribe", language: "en").contains("Не отвечай"))
        #expect(!TranscriptionPrompt.text(forModel: "whisper-1", language: "en").contains("Не отвечай"))
    }

    /// "Auto (ru + en)" sent "ru" to the live stream. Checked on the live API: without the
    /// field the stream recognised an English and a Russian phrase correctly.
    @Test("Авто — поле language потоку не уходит; выбранный язык — уходит")
    func realtimeLanguageOmittedForAuto() {
        let auto = RealtimeTranscriptionConfig.transcription(model: "gpt-realtime-whisper", language: nil)
        #expect(auto["language"] == nil)
        let en = RealtimeTranscriptionConfig.transcription(model: "gpt-realtime-whisper", language: "en")
        #expect(en["language"] as? String == "en")
    }
}
