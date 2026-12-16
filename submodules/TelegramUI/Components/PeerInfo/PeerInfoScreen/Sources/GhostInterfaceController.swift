import Display
import Foundation
import UIKit
import UniformTypeIdentifiers

private typealias InterfaceKey = GhostInterface.Key
private typealias InterfaceDraft = GhostInterface.Snapshot

/// The same modal navigation pattern as the fork's snow editor.
final class GhostInterfaceController: UITableViewController, UIDocumentPickerDelegate {
    private static let savedKey = "GhostGram.interface.presets.v1"
    private var saved: [String: Data] = UserDefaults.standard.dictionary(forKey: GhostInterfaceController.savedKey) as? [String: Data] ?? [:]
    private var names: [String] { self.saved.keys.sorted() }
    private let groups = GhostInterface.Section.allCases

    init() {
        super.init(style: .insetGrouped)
        self.title = "Кастомизация интерфейса"
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.close))
        self.navigationItem.backButtonDisplayMode = .minimal
        self.tableView.rowHeight = UITableView.automaticDimension
        self.tableView.estimatedRowHeight = 48
    }

    @objc private func close() {
        self.dismiss(animated: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 5 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return [self.groups.count, GhostInterface.builtins.count, self.saved.count, 4, 1][section]
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        if section == 2 && self.saved.isEmpty { return nil }
        return ["Внешний вид", "Пресеты", "Мои пресеты", "Управление", ""][section]
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 0 { return "Изменения сохраняются на этом устройстве для всех аккаунтов. Нажмите на значение, чтобы ввести число." }
        if section == 2 && !self.saved.isEmpty { return "Смахните по своему пресету влево, чтобы удалить его." }
        if section == 4 { return "Сброс вернёт стандартный вид. Ваши пресеты, снег и подарки сохранятся." }
        return nil
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
        let row = indexPath.row
        let current = GhostInterface.current
        var content = cell.defaultContentConfiguration()
        content.textProperties.numberOfLines = 0
        switch indexPath.section {
        case 0:
            let group = self.groups[row]
            content.text = group.rawValue
            content.image = UIImage(systemName: ["arrow.up.left.and.arrow.down.right", "person.crop.rectangle", "gift", "diamond", "bubble.left.and.bubble.right", "keyboard"][row])
            let count = group.keys.filter { current.number($0) != $0.standard }.count
            if count > 0 { content.secondaryText = String(count) }
            cell.accessoryType = .disclosureIndicator
        case 1:
            let (name, snapshot) = GhostInterface.builtins[row]
            content.text = name
            if snapshot == current { cell.accessoryType = .checkmark }
        case 2:
            let name = self.names[row]
            content.text = name
            if let data = self.saved[name], let snapshot = try? InterfaceDraft(data: data), snapshot == current {
                cell.accessoryType = .checkmark
            }
        case 3:
            content.text = ["Сохранить как пресет", "Экспорт в JSON", "Импорт из файла", "Вставить JSON"][row]
            content.image = UIImage(systemName: ["plus.circle", "square.and.arrow.up", "doc", "doc.on.clipboard"][row])
            content.textProperties.color = self.view.tintColor
        default:
            content.text = "Сбросить все параметры"
            content.textProperties.color = .systemRed
        }
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        return indexPath.section == 2
    }

    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.section == 2 else { return }
        self.saved.removeValue(forKey: self.names[indexPath.row])
        self.persist()
    }

    private func persist() {
        UserDefaults.standard.set(self.saved, forKey: Self.savedKey)
        self.tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let row = indexPath.row
        switch indexPath.section {
        case 0:
            self.navigationController?.pushViewController(InterfaceControls(group: self.groups[row]), animated: true)
        case 1: self.use(GhostInterface.builtins[row].1)
        case 2:
            if let data = self.saved[self.names[row]], let snapshot = try? InterfaceDraft(data: data) {
                self.use(snapshot)
            } else {
                self.invalid()
            }
        case 3:
            switch row {
            case 0: self.savePreset()
            case 1: self.export(from: indexPath)
            case 2:
                let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json], asCopy: true)
                picker.delegate = self
                self.present(picker, animated: true)
            default:
                guard let text = UIPasteboard.general.string, text.utf8.count <= 32768 else { self.invalid(); return }
                self.read(Data(text.utf8))
            }
        default:
            let alert = UIAlertController(title: "Вернуть стандартный вид?", message: "Ваши пресеты сохранятся.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            alert.addAction(UIAlertAction(title: "Сбросить", style: .destructive) { [weak self] _ in self?.use(InterfaceDraft()) })
            self.present(alert, animated: true)
        }
    }

    private func use(_ snapshot: InterfaceDraft) {
        GhostInterface.apply(snapshot)
        self.tableView.reloadData()
    }

    private func invalid(_ message: String = "Выберите JSON-пресет GhostGram до 32 КБ с допустимыми значениями.") {
        let alert = UIAlertController(title: "Пресеты", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        self.present(alert, animated: true)
    }

    private func savePreset() {
        let alert = UIAlertController(title: "Новый пресет", message: "Название до 40 символов", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "Название" }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Сохранить", style: .default) { [weak self, weak alert] _ in
            guard let self, let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
            let used = self.names + GhostInterface.builtins.map { $0.0 }
            guard !name.isEmpty, name.count <= 40, name.utf8.count <= 240,
                  !used.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else {
                self.invalid("Введите уникальное название от 1 до 40 символов.")
                return
            }
            guard let data = try? GhostInterface.current.encoded() else { self.invalid(); return }
            self.saved[name] = data
            self.persist()
        })
        self.present(alert, animated: true)
    }

    private func export(from indexPath: IndexPath) {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("GhostGram-\(UUID().uuidString).json")
        do {
            try GhostInterface.current.encoded().write(to: file, options: .atomic)
        } catch {
            self.invalid("Не удалось создать файл.")
            return
        }
        let share = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        share.popoverPresentationController?.sourceView = self.tableView
        share.popoverPresentationController?.sourceRect = self.tableView.rectForRow(at: indexPath)
        share.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: file) }
        self.present(share, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let file = urls.first, file.isFileURL else { return }
        do {
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: 32769) ?? Data()
            self.read(data)
        } catch {
            self.invalid()
        }
    }

    private func read(_ data: Data) {
        guard let snapshot = try? InterfaceDraft(data: data) else { self.invalid(); return }
        let changed = InterfaceKey.allCases.filter { snapshot.number($0) != GhostInterface.current.number($0) }.count
        let alert = UIAlertController(title: "Применить пресет?", message: "Параметров изменится: \(changed). Затем можно сохранить пресет под своим именем.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Применить", style: .default) { [weak self] _ in self?.use(snapshot) })
        self.present(alert, animated: true)
    }
}

private final class InterfaceControlCell: UITableViewCell {
    let slider = UISlider()
    private let caption = UILabel()
    private let valueButton = UIButton(type: .system)
    private let resetButton = UIButton(type: .system)
    var changed: ((Int, Bool) -> Void)?
    var enter: (() -> Void)?
    var reset: (() -> Void)?

    init() {
        super.init(style: .default, reuseIdentifier: "control")
        self.selectionStyle = .none
        self.caption.numberOfLines = 0
        self.caption.font = .preferredFont(forTextStyle: .body)
        self.caption.adjustsFontForContentSizeCategory = true
        self.valueButton.titleLabel?.font = .monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        self.resetButton.setImage(UIImage(systemName: "arrow.counterclockwise"), for: .normal)
        let line = UIStackView(arrangedSubviews: [self.caption, self.valueButton, self.resetButton])
        line.spacing = 4
        line.alignment = .center
        let stack = UIStackView(arrangedSubviews: [line, self.slider])
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.contentView.addSubview(stack)
        let margins = self.contentView.layoutMarginsGuide
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: margins.topAnchor),
            stack.bottomAnchor.constraint(equalTo: margins.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
            self.valueButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 72),
            self.valueButton.heightAnchor.constraint(equalToConstant: 44),
            self.resetButton.widthAnchor.constraint(equalToConstant: 44),
            self.resetButton.heightAnchor.constraint(equalToConstant: 44),
            self.slider.heightAnchor.constraint(equalToConstant: 44)
        ])
        self.valueButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        self.valueButton.addTarget(self, action: #selector(self.editNumber), for: .touchUpInside)
        self.resetButton.addTarget(self, action: #selector(self.resetNumber), for: .touchUpInside)
        self.slider.addTarget(self, action: #selector(self.slide), for: .valueChanged)
        self.slider.addTarget(self, action: #selector(self.settle), for: [.touchUpInside, .touchUpOutside, .touchCancel])
    }

    required init?(coder: NSCoder) { return nil }

    func configure(key: InterfaceKey, value: Int) {
        self.caption.text = key.title
        self.slider.minimumValue = Float(key.range.lowerBound)
        self.slider.maximumValue = Float(key.range.upperBound)
        self.slider.value = Float(value)
        self.slider.accessibilityLabel = key.title
        self.resetButton.accessibilityLabel = "Сбросить · \(key.title)"
        self.update(key: key, value: value)
    }

    func update(key: InterfaceKey, value: Int) {
        self.valueButton.setTitle(key.display(value), for: .normal)
        self.valueButton.accessibilityLabel = "\(key.title), \(key.display(value)). Ввести число"
        self.slider.accessibilityValue = key.display(value)
        self.resetButton.isEnabled = key.standard != value
    }

    @objc private func editNumber() { self.enter?() }
    @objc private func resetNumber() { self.reset?() }
    @objc private func slide() { self.changed?(Int(self.slider.value.rounded()), !self.slider.isTracking) }
    @objc private func settle() { self.changed?(Int(self.slider.value.rounded()), true) }
}

private final class InterfaceControls: UIViewController, UITableViewDataSource {
    private let table = UITableView(frame: .zero, style: .insetGrouped)
    private let group: GhostInterface.Section
    private let keys: [InterfaceKey]
    private var draft = GhostInterface.current
    private let preview: GhostInterfacePreview
    private var previewHeight: NSLayoutConstraint?

    init(group: GhostInterface.Section) {
        self.group = group
        self.keys = group.keys
        self.preview = GhostInterfacePreview(group: group)
        super.init(nibName: nil, bundle: nil)
        self.title = group.rawValue
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .systemGroupedBackground
        self.table.dataSource = self
        self.table.estimatedRowHeight = 108
        self.table.rowHeight = UITableView.automaticDimension
        self.table.contentInsetAdjustmentBehavior = .never
        self.table.allowsSelection = false
        self.table.translatesAutoresizingMaskIntoConstraints = false
        self.preview.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(self.preview)
        self.view.addSubview(self.table)
        let guide = self.view.safeAreaLayoutGuide
        let height = self.preview.heightAnchor.constraint(equalToConstant: 144)
        self.previewHeight = height
        NSLayoutConstraint.activate([
            self.preview.topAnchor.constraint(equalTo: guide.topAnchor, constant: 6),
            self.preview.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
            self.preview.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),
            height,
            self.table.topAnchor.constraint(equalTo: self.preview.bottomAnchor),
            self.table.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
            self.table.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            self.table.trailingAnchor.constraint(equalTo: guide.trailingAnchor)
        ])
        self.preview.update(self.draft, focus: self.keys.first)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let available = self.view.safeAreaLayoutGuide.layoutFrame.height
        let ideal: CGFloat = (self.group == .gift || self.group == .nft) ? 205 : 154
        let height = min(ideal, max(70, floor(available * 0.34)))
        if self.previewHeight?.constant != height { self.previewHeight?.constant = height }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        GhostInterface.apply(self.draft)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { self.keys.count }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch self.group {
        case .scale: return "Масштаб экрана умножается на общий. Итоговое значение ограничено диапазоном 80–150%. Текст регулируется отдельно."
        case .header, .messages: return "Для радиуса 0 означает автоматическое скругление. При нехватке места размеры ограничиваются по ширине экрана."
        case .gift, .nft: return "Карточка расширяется по высоте, если подпись или кнопка не помещается. Радиус 0 возвращает штатные углы."
        case .panel: return "Поле ввода и кнопки сохраняют место для нажатия. Эффект стекла зависит от версии iOS."
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = (tableView.dequeueReusableCell(withIdentifier: "control") as? InterfaceControlCell) ?? InterfaceControlCell()
        let key = self.keys[indexPath.row]
        cell.configure(key: key, value: self.draft.number(key))
        cell.changed = { [weak self, weak cell] value, ended in
            guard let self else { return }
            self.draft.set(value, for: key)
            cell?.update(key: key, value: value)
            self.preview.update(self.draft, focus: key)
            if ended { GhostInterface.apply(self.draft) }
        }
        cell.reset = { [weak self] in self?.set(key.standard, at: indexPath) }
        cell.enter = { [weak self] in self?.enterNumber(at: indexPath) }
        return cell
    }

    private func set(_ value: Int, at indexPath: IndexPath) {
        let key = self.keys[indexPath.row]
        self.draft.set(value, for: key)
        self.preview.update(self.draft, focus: key)
        GhostInterface.apply(self.draft)
        self.table.reloadRows(at: [indexPath], with: .none)
    }

    private func enterNumber(at indexPath: IndexPath) {
        let key = self.keys[indexPath.row]
        let limits = key.range
        let alert = UIAlertController(title: key.title, message: "От \(limits.lowerBound) до \(limits.upperBound) · по умолчанию \(key.standard)", preferredStyle: .alert)
        alert.addTextField { field in
            field.keyboardType = limits.lowerBound < 0 ? .numbersAndPunctuation : .numberPad
            field.text = String(self.draft.number(key))
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        let action = UIAlertAction(title: "Применить", style: .default) { [weak self, weak alert] _ in
            guard let input = alert?.textFields?.first?.text, let number = Int(input), limits.contains(number) else { return }
            self?.set(number, at: indexPath)
        }
        alert.addAction(action)
        alert.textFields?.first?.addAction(UIAction { [weak alert] _ in
            let number = Int(alert?.textFields?.first?.text ?? "")
            action.isEnabled = number.map { limits.contains($0) } ?? false
        }, for: .editingChanged)
        self.present(alert, animated: true)
    }
}
