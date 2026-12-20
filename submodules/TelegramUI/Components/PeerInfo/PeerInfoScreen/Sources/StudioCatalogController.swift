import Foundation
import UIKit
import TelegramCore
import UniformTypeIdentifiers
import Compression

final class StudioCatalogController: UITableViewController, UIDocumentPickerDelegate {
    private var gifts = LocalCommandGift.imported
    init() { super.init(style: .insetGrouped) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Мои TGS-подарки"
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(closeCatalog))
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(pick))
    }
    @objc private func closeCatalog() { dismiss(animated: true) }
    @objc private func pick() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
        picker.delegate = self
        present(picker, animated: true)
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { gifts.count + 1 }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "TGS до 1 МБ. Каталог доступен на этом устройстве. Команды создают локальные карточки. Цена и обмен служат для оформления, настоящие звёзды не списываются."
    }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        if indexPath.row == 0 {
            cell.textLabel?.text = "Выбрать TGS из Файлов"
            cell.textLabel?.textColor = view.tintColor
            cell.imageView?.image = UIImage(systemName: "plus.circle.fill")
        } else {
            let g = gifts[indexPath.row - 1]
            cell.textLabel?.text = g.title + "  " + (g.aliases.first ?? "")
            cell.detailTextLabel?.text = "Цена \(g.stars) ⭐️  ·  Обмен \(g.convertStars) ⭐️"
            cell.selectionStyle = .none
        }
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.row == 0 { pick() }
    }
    private func notice(_ message: String) {
        let alert = UIAlertController(title: "Импорт TGS", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let data = Self.readAnimation(url)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self = self else { return }
            guard let data = data else { self.notice("Выбери корректный .tgs до 1 МБ с векторной анимацией без внешних изображений."); return }
            self.form(data, values: [url.deletingPathExtension().lastPathComponent, "", "50", "43"], error: nil)
        }
    }
    private func form(_ data: Data, values: [String], error: String?) {
        let alert = UIAlertController(title: "Новый подарок", message: error ?? "Название, команда, цена и сумма обмена в звёздах.", preferredStyle: .alert)
        for (i, hint) in ["Название", "/гринч", "Стоимость", "Обмен"].enumerated() {
            alert.addTextField { field in
                field.placeholder = hint
                field.accessibilityLabel = hint
                field.text = values[i]
                field.autocorrectionType = .no
                field.autocapitalizationType = .none
                if i >= 2 { field.keyboardType = .numberPad }
            }
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Добавить", style: .default) { [weak self, weak alert] _ in
            guard let self = self, let fields = alert?.textFields, fields.count == 4 else { return }
            let v = fields.map { ($0.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
            let alias = (v[1].hasPrefix("/") ? v[1] : "/" + v[1]).lowercased()
            let problem = LocalCommandGift.installTGS(data: data, title: v[0], alias: alias, price: Int64(v[2]) ?? -1, exchange: Int64(v[3]) ?? -1)
            if let problem = problem {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.form(data, values: v, error: problem) }
            } else {
                self.gifts = LocalCommandGift.imported
                self.tableView.reloadData()
            }
        })
        present(alert, animated: true)
    }
    private static func readAnimation(_ url: URL) -> Data? {
        guard url.pathExtension.lowercased() == "tgs",
              let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, (20...1048576).contains(size),
              let data = try? Data(contentsOf: url), data.count == size else { return nil }
        let bytes = [UInt8](data)
        guard bytes.starts(with: [31, 139, 8]), bytes[3] & 224 == 0 else { return nil }
        var pos = 10
        let end = size - 8
        if bytes[3] & 4 != 0 { pos += 2 + Int(bytes[10]) + 256 * Int(bytes[11]) }
        for flag: UInt8 in [8, 16] where bytes[3] & flag != 0 {
            while pos < end && bytes[pos] != 0 { pos += 1 }
            pos += 1
        }
        if bytes[3] & 2 != 0 { pos += 2 }
        guard pos < end else { return nil }
        func word(_ start: Int) -> UInt32 {
            var result: UInt32 = 0
            for i in 0..<4 { result |= UInt32(bytes[start+i]) << (8*i) }
            return result
        }
        let length = Int(word(size-4))
        guard (1...4194304).contains(length) else { return nil }
        var out = [UInt8](repeating: 0, count: length+1)
        let n = bytes.withUnsafeBufferPointer { input in
            compression_decode_buffer(&out, length+1, input.baseAddress!.advanced(by: pos), end-pos, nil, COMPRESSION_ZLIB)
        }
        guard n == length else { return nil }
        var crc = UInt32.max
        for value in out.prefix(n) {
            crc ^= UInt32(value)
            for _ in 0..<8 { crc = (crc >> 1) ^ (crc & 1 == 1 ? 0xedb88320 : 0) }
        }
        guard ~crc == word(end),
              let obj = try? JSONSerialization.jsonObject(with: Data(out.prefix(n))) as? [String: Any],
              let layers = obj["layers"] as? [[String: Any]], !layers.isEmpty, layers.count <= 1000,
              let fps = obj["fr"] as? Double, fps > 0, fps <= 120,
              let start = obj["ip"] as? Double, let stop = obj["op"] as? Double, stop > start, stop-start <= fps*15,
              let width = obj["w"] as? Int, let height = obj["h"] as? Int,
              (1...2048).contains(width), (1...2048).contains(height) else { return nil }
        if let assets = obj["assets"] as? [[String: Any]], assets.contains(where: { $0["p"] != nil || $0["u"] != nil }) { return nil }
        return data
    }
}
