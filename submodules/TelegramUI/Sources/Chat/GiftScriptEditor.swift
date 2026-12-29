import Foundation
import UIKit
import TelegramCore
import AccountContext
import Display
import EntityKeyboard
import SwiftSignalKit

private final class StudioEmoji: NSTextAttachment {
    let marker: String
    init(id: String, alt: String) {
        self.marker = "{\(id)}"
        super.init(data: nil, ofType: nil)
        let size = CGSize(width: 26, height: 24)
        self.bounds = CGRect(x: 0, y: -5, width: size.width, height: size.height)
        self.image = UIGraphicsImageRenderer(size: size).image { _ in
            (alt as NSString).draw(at: CGPoint(x: 1, y: 0), withAttributes: [.font: UIFont.systemFont(ofSize: 19)])
        }
    }
    required init?(coder: NSCoder) { return nil }
}

struct StudioIntro: Codable {
    var outgoing: Bool
    var kind: String
    var value: String
    var line: String { (outgoing ? "я" : "они") + " | " + kind + " | " + value }
    static func parse(_ parts: [String]) -> StudioIntro? {
        guard parts.count == 3, ["я", "они"].contains(parts[0]),
              ["Текст", "Стикер", "Фото", "GIF"].contains(parts[1]),
              !parts[2].isEmpty, parts[2].count <= 1024 else { return nil }
        return StudioIntro(outgoing: parts[0] == "я", kind: parts[1], value: parts[2])
    }
}

private struct StudioScript: Codable {
    struct Cue: Codable {
        var time: String
        var gift: String
        var caption: String
    }
    var id = UUID()
    var name = "Новый сценарий"
    var countdown = 5
    var cues: [Cue] = []
    var intro: [StudioIntro]?
    var symbols: [String: String]?

    var text: String {
        var lines = ["GHOSTGRAM", "countdown=\(countdown)"]
        lines.append(contentsOf: (intro ?? []).map { $0.line })
        lines.append(contentsOf: cues.map { "\($0.time) | \($0.gift) | \($0.caption)" })
        return lines.joined(separator: "\n")
    }

    static func seconds(_ value: String) -> Double? {
        let parts = value.components(separatedBy: ":")
        guard parts.count == 2, let m = Int(parts[0]), (0...30).contains(m),
              let s = Double(parts[1]), s >= 0, s < 60 else { return nil }
        return Double(m) * 60 + s
    }
    var problem: String? {
        guard !cues.isEmpty, cues.count <= 200 else { return "Добавь от 1 до 200 подарков." }
        guard text.utf8.count < 65536 else { return "Сценарий больше 64 КБ." }
        var previous = -1.0
        for (i, cue) in cues.enumerated() {
            guard let time = Self.seconds(cue.time), time > previous else { return "Подарок №\(i+1) · проверь порядок и время." }
            previous = time
            let alias = cue.gift.hasPrefix("/") ? cue.gift : "/" + cue.gift
            guard !cue.gift.contains("|"), !cue.gift.contains(where: { $0.isWhitespace }),
                  FreddyCommand.studioNFTSlug(cue.gift) != nil || FreddyCommand.parse(alias) != nil else {
                return "Подарок №\(i+1) · выбери подарок или вставь ссылку NFT."
            }
            guard cue.caption.count <= 1024 else { return "Подарок №\(i+1) · сократи подпись до 1024 символов." }
        }
        return nil
    }
}

final class GiftScriptEditor: UIView {
    private weak var chat: ChatControllerImpl?
    private let exit: (String?) -> Void
    private let file: URL
    private let list = UIStackView()
    private let scroll = UIScrollView()
    private let status = UILabel()
    private var library: [StudioScript] = []
    private var draft = StudioScript()
    private var readFailed = false
    private var emojiAliases: [String: String] = [:]

    init(chat: ChatControllerImpl, exit: @escaping (String?) -> Void) {
        self.chat = chat
        self.exit = exit
        let account = chat.context.account.peerId.id._internalGetInt64Value()
        file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GhostGramStudio/\(account).json")
        super.init(frame: .zero)
        backgroundColor = .systemGroupedBackground
        scroll.keyboardDismissMode = .interactive
        list.axis = .vertical
        list.spacing = 12
        status.numberOfLines = 0
        status.textColor = .systemRed
        status.font = .preferredFont(forTextStyle: .footnote)
        addSubview(scroll)
        scroll.addSubview(list)
        addSubview(status)
        for item in [scroll, list, status] { item.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            status.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 56),
            status.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            status.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            scroll.topAnchor.constraint(equalTo: status.bottomAnchor, constant: 6),
            scroll.bottomAnchor.constraint(equalTo: keyboardLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            list.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 8),
            list.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -40),
            list.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16),
            list.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16),
            list.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)
        ])
        if FileManager.default.fileExists(atPath: file.path) {
            do { library = try JSONDecoder().decode([StudioScript].self, from: Data(contentsOf: file)) }
            catch { readFailed = true }
        }
        home()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func page(_ title: String) {
        endEditing(true)
        status.text = nil
        list.arrangedSubviews.forEach { $0.removeFromSuperview() }
        scroll.contentOffset = .zero
        let label = UILabel()
        label.text = title
        label.font = .preferredFont(forTextStyle: .title2).withSize(24)
        label.numberOfLines = 0
        list.addArrangedSubview(label)
    }
    private func button(_ title: String, _ icon: String, _ action: @escaping (GiftScriptEditor) -> Void) -> UIButton {
        var config = UIButton.Configuration.tinted()
        config.title = title
        config.image = UIImage(systemName: icon)
        config.imagePadding = 7
        config.cornerStyle = .large
        config.buttonSize = .large
        let b = UIButton(type: .system)
        b.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            action(self)
        }, for: .touchUpInside)
        b.configuration = config
        return b
    }
    private func row(_ buttons: UIButton...) {
        let line = UIStackView(arrangedSubviews: buttons)
        line.spacing = 8
        line.distribution = .fillEqually
        list.addArrangedSubview(line)
    }
    private func field(_ value: String, _ placeholder: String) -> UITextField {
        let f = UITextField()
        f.borderStyle = .roundedRect
        f.text = value
        f.placeholder = placeholder
        f.accessibilityLabel = placeholder
        f.autocorrectionType = .no
        f.autocapitalizationType = .none
        f.heightAnchor.constraint(equalToConstant: 46).isActive = true
        list.addArrangedSubview(f)
        return f
    }
    private func home() {
        page("Мои сценарии")
        if readFailed { status.text = "Не удалось прочитать библиотеку. Сохранение отключено для защиты файлов." }
        row(button("Создать", "plus") { $0.edit(StudioScript()) },
            button("Вставить", "doc.on.clipboard") { $0.paste() })
        row(button("В студию", "chevron.left") { $0.exit(nil) })
        for script in library {
            row(button("\(script.name) · \(script.cues.count)", "film") { $0.edit(script) })
        }
    }
    private func paste() {
        guard let text = UIPasteboard.general.string, text.utf8.count < 65536 else { status.text = "Скопируй сценарий до 64 КБ."; return }
        let lines = text.split(whereSeparator: { $0.isNewline }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard lines.first == "GHOSTGRAM" else { status.text = "Первая строка должна быть GHOSTGRAM."; return }
        var script = StudioScript()
        for (i, line) in lines.dropFirst().enumerated() {
            if i == 0, line.hasPrefix("countdown="), let n = Int(line.dropFirst(10)), (0...30).contains(n) {
                script.countdown = n
                continue
            }
            let parts = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            if let item = StudioIntro.parse(parts), script.cues.isEmpty {
                var items = script.intro ?? []
                guard items.count < 20 else { status.text = "До 20 сообщений во вступлении."; return }
                items.append(item)
                script.intro = items
                continue
            }
            guard parts.count == 3, script.cues.count < 200 else { status.text = "Проверь строку №\(i+2)."; return }
            script.cues.append(.init(time: parts[0], gift: parts[1], caption: parts[2]))
        }
        edit(script)
    }
    private func edit(_ script: StudioScript) {
        draft = script
        emojiAliases = script.symbols ?? [:]
        timeline()
    }
    private func persist(_ changes: [StudioScript]) -> Bool {
        guard !readFailed else { status.text = "Библиотека недоступна."; return false }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(changes).write(to: file, options: [.atomic, .completeFileProtection])
            library = changes
            return true
        } catch { status.text = "Не удалось сохранить изменения."; return false }
    }
    private func save(play: Bool) {
        if let problem = draft.problem { status.text = problem; return }
        if draft.name.trimmingCharacters(in: .whitespaces).isEmpty { status.text = "Укажи название."; return }
        draft.symbols = emojiAliases
        guard persist([draft] + library.filter { $0.id != draft.id }) else { return }
        if play { endEditing(true); exit(draft.text) } else { home() }
    }
    private func retime(_ factor: Double, _ shift: Int) {
        var updated = draft.cues
        var previous = -1
        for i in updated.indices {
            guard let seconds = StudioScript.seconds(updated[i].time) else {
                status.text = "Проверь время строки \(i + 1)."
                return
            }
            let ms = Int((seconds * 1000.0 / factor).rounded()) + shift
            guard ms >= 0, ms < 1860000, ms > previous else {
                status.text = "После сдвига время выходит за пределы или строки совпадают."
                return
            }
            updated[i].time = String(format: "%02d:%02d.%03d", ms / 60000, ms / 1000 % 60, ms % 1000)
            previous = ms
        }
        draft.cues = updated
        timeline()
    }
    private func timeline() {
        page("Сценарий")
        let name = field(draft.name, "Название")
        name.addAction(UIAction { [weak self, weak name] _ in self?.draft.name = name?.text ?? "" }, for: .editingChanged)
        row(button("Сохранить", "checkmark") { $0.save(play: false) },
            button("Снять", "play.fill") { $0.save(play: true) })
        let timer = button("Отсчёт · \(draft.countdown) с", "timer") { _ in }
        timer.menu = UIMenu(children: (0...30).map { n in
            UIAction(title: "\(n) с", state: n == draft.countdown ? .on : .off) { [weak self] _ in
                self?.draft.countdown = n
                self?.timeline()
            }
        })
        timer.showsMenuAsPrimaryAction = true
        row(button("Вступление · \(draft.intro?.count ?? 0)", "bubble.left.and.bubble.right") { $0.introPage() })
        row(timer, button("Добавить", "plus") { $0.cuePage(nil) })
        if !draft.cues.isEmpty {
            let speed = button("Темп", "speedometer") { _ in }
            speed.menu = UIMenu(children: [0.75, 0.9, 1.1, 1.2, 1.25, 1.5, 2.0].map { factor in
                UIAction(title: "×\(factor) от текущего") { [weak self] _ in self?.retime(factor, 0) }
            })
            speed.showsMenuAsPrimaryAction = true
            let offset = button("Сдвиг", "clock") { _ in }
            offset.menu = UIMenu(children: [-500, -100, -50, -10, 10, 50, 100, 500].map { ms in
                UIAction(title: "\(ms) мс") { [weak self] _ in self?.retime(1, ms) }
            })
            offset.showsMenuAsPrimaryAction = true
            row(speed, offset)
        }
        row(button("Список", "chevron.left") { $0.confirm("Выйти без сохранения?") { $0.home() } },
            button("Копировать", "doc.on.doc") { editor in
                UIPasteboard.general.string = editor.draft.text
                editor.status.text = "Сценарий скопирован."
            })
        for (i, cue) in draft.cues.enumerated() {
            let name = FreddyCommand.studioNFTSlug(cue.gift) ?? cue.gift
            let preview = cue.caption.replacingOccurrences(of: #"\{[0-9]{8,19}\}"#, with: "⭐️", options: .regularExpression)
            let b = button("\(cue.time)   \(name)\n\(preview.prefix(52))", "pencil") { $0.cuePage(i) }
            b.contentHorizontalAlignment = .leading
            b.titleLabel?.numberOfLines = 3
            row(b)
        }
        if library.contains(where: { $0.id == draft.id }) {
            row(button("Удалить сценарий", "trash") {
                $0.confirm("Удалить этот сценарий с устройства?") { editor in
                    if editor.persist(editor.library.filter { $0.id != editor.draft.id }) { editor.home() }
                }
            })
        }
    }
    private func confirm(_ title: String, perform: @escaping (GiftScriptEditor) -> Void) {
        page(title)
        row(button("Отмена", "xmark") { $0.timeline() }, button("Да", "checkmark") { perform($0) })
    }
    private func emojiField(_ initialText: String, _ accessibility: String) -> UITextView {
        let caption = UITextView()
        caption.font = .preferredFont(forTextStyle: .body)
        caption.backgroundColor = .secondarySystemGroupedBackground
        caption.layer.cornerRadius = 12
        caption.accessibilityLabel = accessibility
        let content = NSMutableAttributedString(string: initialText, attributes: [
            .font: UIFont.preferredFont(forTextStyle: .body), .foregroundColor: UIColor.label
        ])
        if let pattern = try? NSRegularExpression(pattern: #"\{([0-9]{8,19})\}"#) {
            for match in pattern.matches(in: content.string, range: NSRange(location: 0, length: content.length)).reversed() {
                let id = (content.string as NSString).substring(with: match.range(at: 1))
                let icon = StudioEmoji(id: id, alt: emojiAliases[id] ?? "⭐️")
                content.replaceCharacters(in: match.range, with: NSAttributedString(attachment: icon))
            }
        }
        caption.attributedText = content
        caption.typingAttributes = [.font: UIFont.preferredFont(forTextStyle: .body), .foregroundColor: UIColor.label]
        caption.selectedRange = NSRange(location: caption.text.utf16.count, length: 0)
        caption.heightAnchor.constraint(equalToConstant: 106).isActive = true
        list.addArrangedSubview(caption)
        let premium = button("Премиум-эмодзи", "face.smiling") { _ in }
        premium.addAction(UIAction { [weak self, weak premium, weak caption] _ in
            guard let self = self, let source = premium, let caption = caption else { return }
            self.pickEmoji(source: source, caption: caption)
        }, for: .touchUpInside)
        row(premium)
        return caption
    }

    private func introPage() {
        page("Вступление")
        row(button("К сценарию", "chevron.left") { $0.timeline() })
        let hint = UILabel()
        hint.font = .preferredFont(forTextStyle: .footnote)
        hint.textColor = .secondaryLabel
        hint.numberOfLines = 0
        hint.text = "Сообщения появятся до первого подарка. Нажми на реплику, чтобы поменять сторону. Медиа доступны только в исходном чате."
        list.addArrangedSubview(hint)
        let items = draft.intro ?? []
        for (index, item) in items.enumerated() {
            let title = item.kind == "Текст" ? String(item.value.prefix(42)) : item.kind
            row(button("\(index + 1). \(item.outgoing ? "Я" : "Собеседник") · \(title)", "arrow.left.arrow.right") { editor in
                editor.draft.intro?[index].outgoing.toggle()
                editor.introPage()
            })
            row(button("Выше", "arrow.up") { editor in
                if index > 0 { editor.draft.intro?.swapAt(index, index - 1); editor.introPage() }
            }, button("Удалить", "trash") { editor in
                editor.draft.intro?.remove(at: index)
                editor.introPage()
            })
        }
        guard items.count < 20 else { status.text = "До 20 сообщений."; return }
        let side = UISegmentedControl(items: ["Собеседник", "Я"])
        side.selectedSegmentIndex = 0
        list.addArrangedSubview(side)
        let caption = emojiField("", "Текст вступления")
        row(button("Добавить текст", "plus.bubble") { editor in
            let raw = NSMutableString(string: caption.textStorage.string)
            caption.textStorage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: caption.textStorage.length), options: .reverse) { value, range, _ in
                if let icon = value as? StudioEmoji { raw.replaceCharacters(in: range, with: icon.marker) }
            }
            let value = (raw as String).components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            guard !value.isEmpty, value.count <= 1024 else { editor.status.text = "Введи от 1 до 1024 символов."; return }
            editor.draft.intro = items + [StudioIntro(outgoing: side.selectedSegmentIndex == 1, kind: "Текст", value: value)]
            editor.introPage()
        })
        let media = button("Стикер, фото или GIF из чата", "photo") { _ in }
        var actions: [UIAction] = []
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM HH:mm:ss"
        if let chat = chat {
            let owner = chat.context.account.peerId.toInt64()
            chat.chatDisplayNode.historyNode.forEachMessageInCurrentHistoryView { raw in
                guard let kind = FreddyGift.introKind(EngineMessage(raw)) else { return true }
                let date = formatter.string(from: Date(timeIntervalSince1970: Double(raw.timestamp)))
                let value = "\(owner):\(raw.id.peerId.toInt64()):\(raw.id.id)"
                actions.append(UIAction(title: "\(kind) · \(date)") { [weak self] _ in
                    self?.draft.intro = items + [StudioIntro(outgoing: side.selectedSegmentIndex == 1, kind: kind, value: value)]
                    self?.introPage()
                })
                return true
            }
        }
        if actions.isEmpty {
            media.configuration?.title = "В загруженной части чата нет медиа"
            media.isEnabled = false
        } else {
            media.menu = UIMenu(children: actions)
            media.showsMenuAsPrimaryAction = true
        }
        row(media)
        if !items.isEmpty {
            row(button("Готово", "checkmark") { $0.timeline() })
        }
    }

    private func cuePage(_ index: Int?) {
        page(index.map { "Подарок №\($0+1)" } ?? "Добавить подарок")
        let old = index.map { draft.cues[$0] }
        let next = (draft.cues.last.flatMap { StudioScript.seconds($0.time) } ?? -3) + 3
        let ms = Int((next * 1000).rounded())
        let initial = String(format: "%02d:%02d.%03d", ms / 60000, ms / 1000 % 60, ms % 1000)
        let time = field(old?.time ?? initial, "Время · 00:03.250")
        let gift = field(old?.gift ?? "мишка", "Команда или ссылка t.me/nft/…")
        let catalog = button("Выбрать подарок", "gift") { _ in }
        catalog.menu = UIMenu(children: LocalCommandGift.all.compactMap { item -> UIAction? in
            guard let alias = item.aliases.first else { return nil }
            return UIAction(title: item.title) { [weak gift] _ in gift?.text = String(alias.dropFirst()) }
        })
        catalog.showsMenuAsPrimaryAction = true
        row(catalog)
        let caption = emojiField(old?.caption ?? "", "Подпись к подарку")
        let commit: (GiftScriptEditor) -> Bool = { editor in
                let stamp = (time.text ?? "").trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
                let key = (gift.text ?? "").trimmingCharacters(in: .whitespaces)
                let raw = NSMutableString(string: caption.textStorage.string)
                caption.textStorage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: caption.textStorage.length), options: .reverse) { value, range, _ in
                    if let icon = value as? StudioEmoji { raw.replaceCharacters(in: range, with: icon.marker) }
                }
                let text = (raw as String).components(separatedBy: .newlines).joined(separator: " ")
                let item = StudioScript.Cue(time: stamp, gift: key, caption: text)
                var test = StudioScript()
                test.cues = [item]
                if let problem = test.problem { editor.status.text = problem; return false }
                if let index = index {
                    editor.draft.cues[index] = item
                } else if editor.draft.cues.count < 200 {
                    editor.draft.cues.append(item)
                } else { editor.status.text = "Максимум 200 подарков."; return false }
                return true
        }
        row(button("Назад", "chevron.left") { $0.timeline() },
            button("Готово", "checkmark") { if commit($0) { $0.timeline() } })
        if let i = index {
            let up = button("Выше", "arrow.up") { if commit($0) { $0.move(i, i-1) } }
            let down = button("Ниже", "arrow.down") { if commit($0) { $0.move(i, i+1) } }
            up.isEnabled = i > 0
            down.isEnabled = i+1 < draft.cues.count
            row(up, down)
            row(button("Удалить строку", "trash") {
                $0.confirm("Убрать подарок №\(i+1)?") { editor in
                    editor.draft.cues.remove(at: i)
                    editor.timeline()
                }
            })
        }
    }
    private func move(_ i: Int, _ j: Int) {
        guard draft.cues.indices.contains(j) else { return }
        let a = draft.cues[i].time
        let b = draft.cues[j].time
        draft.cues.swapAt(i, j)
        draft.cues[i].time = a
        draft.cues[j].time = b
        timeline()
    }
    private func pickEmoji(source: UIView, caption: UITextView) {
        guard let chat = chat else { return }
        let selection = caption.selectedRange
        endEditing(true)
        let context = chat.context
        let picker = context.sharedContext.makeEmojiStatusSelectionController(
            context: context,
            mode: .backgroundSelection(completion: { [weak self, weak caption] file in
                guard let file = file, let caption = caption, caption.window != nil else { return }
                let id = String(file.fileId.id)
                var symbol = "⭐️"
                for attribute in file.attributes {
                    if case let .CustomEmoji(_, _, alt, _) = attribute, !alt.isEmpty { symbol = alt; break }
                }
                self?.emojiAliases[id] = symbol
                let length = caption.textStorage.length
                let range = selection.location != NSNotFound && NSMaxRange(selection) <= length
                    ? selection : NSRange(location: length, length: 0)
                let icon = StudioEmoji(id: id, alt: symbol)
                caption.textStorage.replaceCharacters(in: range, with: NSAttributedString(attachment: icon))
                caption.selectedRange = NSRange(location: range.location + 1, length: 0)
                caption.typingAttributes = [.font: UIFont.preferredFont(forTextStyle: .body), .foregroundColor: UIColor.label]
                caption.scrollRangeToVisible(caption.selectedRange)
            }),
            sourceView: source,
            emojiContent: EmojiPagerContentComponent.emojiInputData(
                context: context, animationCache: context.animationCache,
                animationRenderer: context.animationRenderer, isStandalone: false,
                subject: .emoji, hasTrending: false, topReactionItems: [],
                areUnicodeEmojiEnabled: false, areCustomEmojiEnabled: true,
                chatPeerId: context.account.peerId, selectedItems: Set()
            ) |> map { $0 },
            currentSelection: nil, color: nil, destinationItemView: { nil }
        )
        chat.present(picker, in: .window(.root))
    }
}
