import Foundation
import UIKit
import ReplayKit
import SwiftSignalKit
import Display
import TelegramCore
import AccountContext
import PresentationDataUtils
import TelegramPresentationData
import AlertUI
import AppBundle
import ChatInterfaceState
import ChatPresentationInterfaceState
import ChatControllerInteraction

extension ChatControllerImpl {
    @discardableResult
    func handleFreddyCommand(_ messages: [EnqueueMessage]) -> Bool {
        if messages.count == 1, case let .message(text, _, _, nil, _, _, _, _, _, _) = messages[0],
           ["/студия", "/сцена"].contains(text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) {
            guard DemoWallet.isEnabled, case let .peer(id) = self.chatLocation,
                  FreddyGift.isPersonalChat(id), id != self.context.account.peerId,
                  self.giftStudio == nil else { return true }
            self.updateChatPresentationInterfaceState(animated: false, interactive: false) { state in
                state.updatedInterfaceState { $0.withUpdatedComposeInputState(ChatTextInputState(inputText: NSAttributedString())) }
            }
            self.view.endEditing(true)
            self.giftStudio = ChatGiftStudio(self)
            self.giftStudio?.menu()
            return true
        }
        guard DemoWallet.isEnabled, messages.count == 1,
              case let .message(text, attributes, _, mediaReference, _, _, _, _, _, _) = messages[0],
              mediaReference == nil, let command = FreddyCommand.parse(text) else { return false }
        guard case let .peer(peerId) = self.chatLocation, FreddyGift.isPersonalChat(peerId),
              self.presentationInterfaceState.interfaceState.editMessage == nil else {
            self.present(textAlertController(context: self.context, title: command.gift.title, text: "Команда доступна только в личном чате.", actions: [TextAlertAction(type: .defaultAction, title: "OK", action: {})]), in: .window(.root))
            return true
        }
        guard let path = command.gift.animationPath(bundle: getAppBundle()),
              let data = try? Data(contentsOf: URL(fileURLWithPath: path)), !data.isEmpty else {
            self.present(textAlertController(context: self.context, title: command.gift.title, text: "Не найден файл анимации. Установите последнюю сборку клиента.", actions: [TextAlertAction(type: .defaultAction, title: "OK", action: {})]), in: .window(.root))
            return true
        }
        let textEntities = attributes.compactMap { ($0 as? TextEntitiesMessageAttribute)?.entities }.flatMap { $0 }
        let captionEntities = FreddyGift.captionEntities(commandText: text, entities: textEntities)
        let gift = FreddyGift.make(account: self.context.account, data: data, definition: command.gift)
        self.hintPlayNextOutgoingGift()
        self.updateChatPresentationInterfaceState(animated: false, interactive: false) { state in
            state.updatedInterfaceState { $0.withUpdatedReplyMessageSubject(nil).withUpdatedComposeInputState(ChatTextInputState(inputText: NSAttributedString())) }
        }
        let _ = (addLocalDemoGift(account: self.context.account, peerId: peerId, gift: gift, text: command.caption, entities: captionEntities, synchronize: false)
        |> deliverOnMainQueue).startStandalone()
        return true
    }
}

final class ChatGiftStudio: NSObject, RPPreviewViewControllerDelegate, UITextFieldDelegate {
    private let keyboardAnchor = UITextField(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
    private var showKeyboard: Bool {
        get { UserDefaults.standard.bool(forKey: "gg.studio.keyboard") }
        set { UserDefaults.standard.set(newValue, forKey: "gg.studio.keyboard") }
    }
    // Keep studio keystrokes out of the real chat composer.
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        return false
    }
    func textFieldShouldReturn(_ textField: UITextField) -> Bool { false }

    private func startCountdown() {
        if showKeyboard {
            keyboardAnchor.delegate = self
            keyboardAnchor.tintColor = .clear
            keyboardAnchor.textColor = .clear
            keyboardAnchor.isAccessibilityElement = false
            overlay.addSubview(keyboardAnchor)
            keyboardAnchor.becomeFirstResponder()
        }
        schedule(.now() + (showKeyboard ? 0.7 : 0.4)) { studio in
            studio.chat?.chatDisplayNode.historyNode.scrollToEndOfHistory()
            studio.tick(studio.countdown)
        }
    }
    private weak var chat: ChatControllerImpl?
    private var editor: GiftScriptEditor?
    private let overlay = UIView()
    private let label = UILabel()
    private enum Source {
        case local(StarGift)
        case collectible(String)
    }
    private struct Row {
        let line: Int
        let time: Double
        let source: Source
        let caption: String
        let original: String
        let requiredEmoji: Int
    }
    private var rows: [Row] = []
    private var collectibles: [String: StarGift] = [:]
    private var cues: [(Double, StarGift, String, [MessageTextEntity])] = []
    private let preparation = MetaDisposable()
    private var generation = 0
    private var intro: [StudioIntro] = []
    private var introFrames: [EngineMessage] = []
    private var frames: [EngineMessage] = []
    private var recordingTimes: [Int] = []
    private var firstTap: TimeInterval?
    private var replaying = false
    private var takeNumber: Int32 = 0
    private var repeatKey: String {
        "gg.studio.last." + String(chat?.context.account.peerId.toInt64() ?? 0)
    }
    private var index = 0
    private var countdown = 5
    private var active = false {
        didSet {
            if oldValue != active {
                chat?.chatTitleView?.studioOnline = active
            }
        }
    }
    private var playing = false
    private var recording = false
    private var starting = false
    private var stopping = false
    private var task: DispatchWorkItem?
    private var automatic: Bool {
        get { UserDefaults.standard.bool(forKey: "gg.studio.record") }
        set { UserDefaults.standard.set(newValue, forKey: "gg.studio.record") }
    }
    private var confetti: Bool {
        get { !UserDefaults.standard.bool(forKey: "gg.studio.hideConfetti") }
        set { UserDefaults.standard.set(!newValue, forKey: "gg.studio.hideConfetti") }
    }
    private var tap: Bool {
        get { UserDefaults.standard.bool(forKey: "gg.studio.tap") }
        set { UserDefaults.standard.set(newValue, forKey: "gg.studio.tap") }
    }
    init(_ chat: ChatControllerImpl) {
        self.chat = chat
        super.init()
    }
    private var presenter: UIViewController? {
        var root = chat?.view.window?.rootViewController
        while let next = root?.presentedViewController { root = next }
        return root
    }
    func menu(_ error: String? = nil) {
        if replaying { resetScene(restore: true) }
        replaying = false
        guard let root = presenter else { chat?.giftStudio = nil; return }
        let alert = UIAlertController(title: "Студия · локальная сцена", message: error ?? "Скопируй сценарий GHOSTGRAM. Вставка запускает отсчёт. Удерживай экран для повтора или выхода. Карточки видны только в сцене.", preferredStyle: .alert)
        func option(_ title: String, _ action: @escaping () -> Void) {
            alert.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                    guard let self = self, self.chat?.giftStudio === self else { return }
                    action()
                }
            })
        }
        option(automatic ? "Запись: ReplayKit" : "Запись: снимаю сам") { self.automatic.toggle(); self.menu() }
        option(confetti ? "Конфетти: вкл" : "Конфетти: выкл") { self.confetti.toggle(); self.menu() }
        option(showKeyboard ? "Клавиатура: вкл" : "Клавиатура: выкл") { self.showKeyboard.toggle(); self.menu() }
        option(tap ? "Подарки: по касанию" : "Подарки: по времени") { self.tap.toggle(); self.menu() }
        if let last = UserDefaults.standard.string(forKey: repeatKey) {
            option("Повторить последний дубль") { self.replaying = true; self.load(last) }
            option("Скопировать дубль с таймингами") { UIPasteboard.general.string = last; self.menu("Скопировано. В редакторе нажми «Вставить».") }
        }
        option("Редактор и мои сценарии") { self.openEditor() }
        option("Вставить и начать") { self.load(UIPasteboard.general.string) }
        alert.addAction(UIAlertAction(title: "Закрыть", style: .cancel) { [weak self] _ in self?.finish() })
        root.present(alert, animated: true)
    }
    private func openEditor() {
        guard let chat = chat else { return }
        let panel = GiftScriptEditor(chat: chat) { [weak self] script in
            guard let self = self else { return }
            self.editor?.removeFromSuperview()
            self.editor = nil
            if let script = script { self.load(script) } else { self.menu() }
        }
        editor = panel
        panel.frame = chat.view.bounds
        panel.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        chat.view.addSubview(panel)
    }
    private func load(_ input: String?) {
        guard let chat = chat, let text = input, text.utf8.count < 65536 else {
            menu("Скопируй текст сценария до 64 КБ."); return
        }
        let lines = text.split(whereSeparator: { $0.isNewline }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard lines.first == "GHOSTGRAM" else { menu("Первая строка должна быть GHOSTGRAM."); return }
        intro.removeAll()
        introFrames.removeAll()
        cues.removeAll()
        rows.removeAll()
        collectibles.removeAll()
        generation += 1
        countdown = 5
        var gifts: [Int64: StarGift] = [:]
        for (i, line) in lines.dropFirst().enumerated() {
            if i == 0, line.hasPrefix("countdown="), let n = Int(line.dropFirst(10)), (0...30).contains(n) {
                countdown = n
                continue
            }
            let parts = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            if let item = StudioIntro.parse(parts), rows.isEmpty {
                guard intro.count < 20 else { menu("До 20 сообщений во вступлении."); return }
                intro.append(item)
                continue
            }
            let time = parts[0].components(separatedBy: ":")
            guard parts.count == 3, time.count == 2, let m = Int(time[0]), (0...30).contains(m),
                  let s = Double(time[1]), s >= 0, s < 60, Double(m)*60+s > (rows.last?.time ?? -1),
                  rows.count < 200, parts[2].count <= 1024 else {
                menu("Проверь строку №\(i+2). Формат: 00:01.000 | подарок или ссылка NFT | подпись"); return
            }
            let markers = try! NSRegularExpression(pattern: #"\{([0-9]{8,19})\}"#)
            let range = NSRange(location: 0, length: parts[2].utf16.count)
            let required = markers.numberOfMatches(in: parts[2], range: range)
            let caption = markers.stringByReplacingMatches(in: parts[2], range: range, withTemplate: " $1 ").trimmingCharacters(in: .whitespaces)
            if let slug = FreddyCommand.studioNFTSlug(parts[1]) {
                rows.append(Row(line: i+2, time: Double(m)*60+s, source: .collectible(slug), caption: caption, original: parts[2], requiredEmoji: required))
                continue
            }
            guard let command = FreddyCommand.parse(parts[1].hasPrefix("/") ? parts[1] : "/" + parts[1]) else {
                menu("Строка №\(i+2): неизвестный подарок. Вставь ссылку вида https://t.me/nft/PlushPepe-123."); return
            }
            let d = command.gift
            if gifts[d.id] == nil {
                guard let path = d.animationPath(bundle: getAppBundle()),
                      let data = try? Data(contentsOf: URL(fileURLWithPath: path)), !data.isEmpty else { menu("Нет анимации: " + d.title); return }
                gifts[d.id] = FreddyGift.make(account: chat.context.account, data: data, definition: d)
            }
            if let gift = gifts[d.id] { rows.append(Row(line: i+2, time: Double(m)*60+s, source: .local(gift), caption: caption, original: parts[2], requiredEmoji: required)) }
        }
        guard !rows.isEmpty else { menu("Добавь хотя бы один подарок."); return }
        active = true
        firstTap = nil
        recordingTimes.removeAll()
        frames.removeAll()
        takeNumber = Int32.random(in: 1...500000)
        label.isHidden = false
        index = 0
        overlay.frame = chat.view.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        chat.view.addSubview(overlay)
        label.frame = overlay.bounds
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        label.textAlignment = .center
        label.font = .boldSystemFont(ofSize: 64)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        overlay.addSubview(label)
        overlay.gestureRecognizers = nil
        overlay.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        overlay.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(stopGesture(_:))))
        NotificationCenter.default.addObserver(self, selector: #selector(background), name: UIApplication.didEnterBackgroundNotification, object: nil)
        if automatic && (RPScreenRecorder.shared().isRecording || !RPScreenRecorder.shared().isAvailable) {
            overlay.removeFromSuperview()
            active = false
            menu("Запись ReplayKit недоступна. Если пишешь экран самостоятельно, выбери «Снимаю сам».")
            return
        }
        label.font = .systemFont(ofSize: 18, weight: .semibold)
        prepareNext()
    }
    private func loadFailed(_ reason: String) {
        generation += 1
        preparation.set(nil)
        active = false
        overlay.removeFromSuperview()
        NotificationCenter.default.removeObserver(self)
        menu(reason)
    }
    private func prepareIntro(_ chat: ChatControllerImpl) {
        guard case let .peer(id) = chat.chatLocation,
              let peer = chat.presentationInterfaceState.renderedPeer?.peer, peer.id == id else {
            loadFailed("Открой личный чат заново."); return
        }
        let token = generation
        let item = intro[introFrames.count]
        let owner = chat.context.account.peerId
        label.text = "Вступление · \(introFrames.count + 1) из \(intro.count)"
        let source: Signal<EngineMessage?, NoError>
        var text = ""
        var required = 0
        if item.kind == "Текст" {
            source = .single(nil)
            let pattern = try! NSRegularExpression(pattern: #"\{([0-9]{8,19})\}"#)
            let range = NSRange(location: 0, length: item.value.utf16.count)
            required = pattern.numberOfMatches(in: item.value, range: range)
            text = pattern.stringByReplacingMatches(in: item.value, range: range, withTemplate: " $1 ").trimmingCharacters(in: .whitespaces)
        } else {
            let parts = item.value.components(separatedBy: ":")
            guard parts.count == 3, parts[0] == String(owner.toInt64()), parts[1] == String(id.toInt64()),
                  let number = Int32(parts[2]), number > 0 else {
                loadFailed("Медиа вступления доступно только в исходном чате. Выбери его заново."); return
            }
            let messageId = EngineMessage.Id(peerId: id, namespace: Namespaces.Message.Cloud, id: number)
            source = chat.context.engine.data.get(TelegramEngine.EngineData.Item.Messages.Message(id: messageId))
        }
        let me = chat.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: owner))
        let caption = FreddyGift.resolveCaption(account: chat.context.account, text: text, entities: [])
        let pending = combineLatest(me, source, caption)
        |> take(1)
        |> timeout(20.0, queue: .mainQueue(), alternate: .single((nil, nil, ("", []))))
        |> deliverOnMainQueue
        preparation.set(pending.start(next: { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self, self.active, self.generation == token else { return }
                guard let account = result.0, result.2.1.count >= required else {
                    self.loadFailed("Не удалось загрузить вступление. Проверь подключение и эмодзи."); return
                }
                if item.kind != "Текст" {
                    guard let message = result.1, FreddyGift.introKind(message) == item.kind else {
                        self.loadFailed("Медиа вступления недоступно. Выбери другое в редакторе."); return
                    }
                }
                let frame = FreddyGift.introMessage(peer: EnginePeer(peer), account: account, outgoing: item.outgoing,
                    serial: self.takeNumber * 256 + 201 + Int32(self.introFrames.count),
                    text: result.2.0, entities: result.2.1, source: result.1)
                self.introFrames.append(frame)
                self.prepareNext()
            }
        }))
    }
    private func prepareNext() {
        guard active, let chat = chat else { return }
        if cues.count == rows.count && introFrames.count < intro.count {
            prepareIntro(chat)
            return
        }
        guard cues.count < rows.count else {
            preparation.set(nil)
            label.font = .boldSystemFont(ofSize: 64)
            frames = introFrames
            chat.chatDisplayNode.historyNode.studioFrames.set(.single(frames))
            chat.chatDisplayNode.historyNode.scrollToEndOfHistory()
            startCountdown()
            return
        }
        let row = rows[cues.count]
        let token = generation
        label.text = "Подготовка подарков · \(cues.count + 1) из \(rows.count)"
        let source: Signal<StarGift?, NoError>
        switch row.source {
        case let .local(gift):
            source = .single(gift)
        case let .collectible(slug):
            if let cached = collectibles[slug.lowercased()] {
                source = .single(cached)
            } else {
                let resources = chat.context.engine.resources
                source = chat.context.engine.payments.getUniqueStarGift(slug: slug)
                |> map { item -> StarGift? in
                    guard item.slug.lowercased() == slug.lowercased() else { return nil }
                    return .unique(item)
                }
                |> `catch` { _ -> Signal<StarGift?, NoError> in .single(nil) }
                |> mapToSignal { gift -> Signal<StarGift?, NoError> in
                    guard let gift = gift, case let .unique(item) = gift else { return .single(nil) }
                    var files: [TelegramMediaFile] = []
                    var hasModel = false
                    for attribute in item.attributes {
                        switch attribute {
                        case let .model(_, file, _, _):
                            hasModel = true
                            files.append(file)
                        case let .pattern(_, file, _):
                            files.append(file)
                        default: break
                        }
                    }
                    guard hasModel else { return .single(nil) }
                    let downloads = files.map { file in
                        return Signal<Bool, NoError> { subscriber in
                            let reference = FileMediaReference.standalone(media: file)
                            return resources.fetch(reference: reference.resourceReference(file.resource),
                                userLocation: .other, userContentType: MediaResourceUserContentType(file: file)).start(error: { _ in
                                    subscriber.putNext(false)
                                    subscriber.putCompletion()
                                }, completed: {
                                    subscriber.putNext(true)
                                    subscriber.putCompletion()
                                })
                        }
                    }
                    return combineLatest(downloads) |> map { values -> StarGift? in
                        return values.contains(false) ? nil : gift
                    }
                }
            }
        }
        let caption = FreddyGift.resolveCaption(account: chat.context.account, text: row.caption, entities: [])
        let pending = combineLatest(source, caption)
        |> take(1)
        |> timeout(20.0, queue: .mainQueue(), alternate: .single((nil, ("", []))))
        |> deliverOnMainQueue
        preparation.set(pending.start(next: { [weak self] pair in
            DispatchQueue.main.async {
                guard let self = self, self.active, self.generation == token else { return }
                guard let gift = pair.0 else {
                    self.loadFailed("Строка №\(row.line): не удалось загрузить подарок. Проверь ссылку и подключение."); return
                }
                if case let .collectible(slug) = row.source { self.collectibles[slug.lowercased()] = gift }
                let (text, entities) = pair.1
                if entities.count < row.requiredEmoji {
                    self.loadFailed("Строка №\(row.line): проверь ID премиум-эмодзи."); return
                }
                self.cues.append((row.time, gift, text, entities))
                self.prepareNext()
            }
        }))
    }
    private func schedule(_ deadline: DispatchTime, _ action: @escaping (ChatGiftStudio) -> Void) {
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.active else { return }
            action(self)
        }
        task = work
        DispatchQueue.main.asyncAfter(deadline: deadline, execute: work)
    }
    private func tick(_ n: Int) {
        if n > 0 {
            label.text = String(n)
            schedule(.now() + 1) { $0.tick(n-1) }
            return
        }
        label.isHidden = true
        guard automatic else { begin(); return }
        let recorder = RPScreenRecorder.shared()
        recorder.isMicrophoneEnabled = false
        starting = true
        recorder.startRecording { error in
            DispatchQueue.main.async {
                self.starting = false
                self.recording = error == nil
                if !self.active { self.finish(); return }
                if let error = error {
                    self.resetScene(restore: true)
                    self.menu(error.localizedDescription)
                } else { self.begin() }
            }
        }
    }
    private func begin() {
        // Start the script clock only after a clean lead-in, including in ReplayKit.
        playing = false
        schedule(.now() + 3.0) { studio in
            studio.playing = true
            if studio.replaying || !studio.tap { studio.next(.now()) }
        }
    }
    private func next(_ start: DispatchTime) {
        guard index < cues.count else { return }
        schedule(start + cues[index].0) { studio in
            studio.showGift()
            if studio.active { studio.next(start) }
        }
    }
    @objc private func tapped() {
        if playing && tap && !replaying && index < cues.count {
            let now = ProcessInfo.processInfo.systemUptime
            let origin = firstTap ?? now
            firstTap = origin
            recordingTimes.append(max((recordingTimes.last ?? -1) + 1, Int(((now-origin)*1000).rounded())))
            showGift()
        }
    }
    @objc private func background() { finish() }
    @objc private func stopGesture(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        if recording || starting || !playing { finish(); return }
        guard let root = presenter else { return }
        playing = false
        task?.cancel()
        let panel = UIAlertController(title: "Дубль", message: "Настоящая переписка сохранена.", preferredStyle: .alert)
        if index < cues.count {
            panel.addAction(UIAlertAction(title: "Заново с начала", style: .default) { [weak self] _ in
                guard let self = self else { return }
                self.frames.removeAll()
                self.recordingTimes.removeAll()
                self.firstTap = nil
                self.index = 0
                self.takeNumber = Int32.random(in: 1...500000)
                self.frames = self.introFrames
                self.chat?.chatDisplayNode.historyNode.studioFrames.set(.single(self.frames))
                self.label.isHidden = false
                self.startCountdown()
            })
        }
        if let last = UserDefaults.standard.string(forKey: repeatKey) {
            panel.addAction(UIAlertAction(title: "Повторить последний дубль", style: .default) { [weak self] _ in
                self?.resetScene(restore: false)
                self?.replaying = true
                self?.load(last)
            })
        }
        panel.addAction(UIAlertAction(title: "Очистить сцену", style: .default) { [weak self] _ in
            guard let self = self else { return }
            self.frames.removeAll()
            self.chat?.chatDisplayNode.historyNode.studioFrames.set(.single([]))
            self.playing = true
            self.index = self.cues.count
            if self.showKeyboard { self.keyboardAnchor.becomeFirstResponder() }
        })
        panel.addAction(UIAlertAction(title: "Вернуться в чат", style: .cancel) { [weak self] _ in self?.finish() })
        root.present(panel, animated: true)
    }
    private func showGift() {
        guard index < cues.count else { return }
        guard let chat = chat, chat.view.window != nil, case let .peer(id) = chat.chatLocation,
              DemoWallet.isEnabled else { finish(); return }
        let cue = cues[index]
        index += 1
        guard let author = chat.presentationInterfaceState.renderedPeer?.peer, author.id == id else { finish(); return }
        let message = FreddyGift.studioMessage(author: EnginePeer(author), accountId: chat.context.account.peerId,
            serial: takeNumber * 256 + Int32(index), gift: cue.1, text: cue.2, entities: cue.3)
        frames.append(message)
        chat.chatDisplayNode.historyNode.studioFrames.set(.single(frames))
        // Studio cards never enter Telegram's unread ranges. Fire once per cue,
        // outside the timer used to advance the script.
        if confetti && !UIAccessibility.isReduceMotionEnabled {
            let take = takeNumber
            let revision = generation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                guard let self = self, self.active, self.playing, self.generation == revision,
                      self.takeNumber == take, !self.frames.isEmpty, let chat = self.chat,
                      chat.isNodeLoaded, chat.view.window != nil else { return }
                chat.chatDisplayNode.playConfettiAnimation()
            }
        }
        if index == cues.count {
            var lines = ["GHOSTGRAM", "countdown=\(countdown)"]
            lines.append(contentsOf: intro.map { $0.line })
            for (i, row) in rows.enumerated() {
                let ms = recordingTimes.count == rows.count ? recordingTimes[i] : Int((row.time*1000).rounded())
                let time = String(format: "%02d:%02d.%03d", ms / 60000, ms / 1000 % 60, ms % 1000)
                let name: String
                switch row.source {
                case let .local(gift):
                    guard case let .generic(value) = gift, let alias = LocalCommandGift.all.first(where: { $0.id == value.id })?.aliases.first else { return }
                    name = alias
                case let .collectible(slug): name = "https://t.me/nft/" + slug
                }
                lines.append("\(time) | \(name) | \(row.original)")
            }
            UserDefaults.standard.set(lines.joined(separator: "\n"), forKey: repeatKey)
            if recording { schedule(.now() + 2) { $0.finish() } }
        }
    }
    private func resetScene(restore: Bool) {
        keyboardAnchor.resignFirstResponder()
        keyboardAnchor.removeFromSuperview()
        generation += 1
        active = false
        playing = false
        task?.cancel()
        frames.removeAll()
        overlay.removeFromSuperview()
        NotificationCenter.default.removeObserver(self)
        if let chat = chat, chat.isNodeLoaded {
            chat.chatDisplayNode.historyNode.studioFrames.set(.single(restore ? nil : []))
        }
    }
    func finish() {
        resetScene(restore: !recording && !starting && !stopping)
        editor?.removeFromSuperview()
        editor = nil
        preparation.set(nil)
        guard !starting && !stopping else { return }
        guard recording else {
            if chat?.giftStudio === self { chat?.giftStudio = nil }
            return
        }
        recording = false
        stopping = true
        RPScreenRecorder.shared().stopRecording { preview, error in
            DispatchQueue.main.async {
                self.stopping = false
                self.resetScene(restore: true)
                guard let preview = preview, let root = self.presenter else {
                    self.menu(error?.localizedDescription ?? "Предпросмотр недоступен.")
                    return
                }
                preview.previewControllerDelegate = self
                root.present(preview, animated: true)
            }
        }
    }
    func previewControllerDidFinish(_ previewController: RPPreviewViewController) {
        previewController.dismiss(animated: true)
        if chat?.giftStudio === self { chat?.giftStudio = nil }
    }
}
