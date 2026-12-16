import AVFoundation
import Display
import UIKit

final class GhostVoiceController: UITableViewController, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    private var options = GhostVoice.load()
    private let toggle = UISwitch()
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var previous: (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)?
    private var busy = false
    private var generation = 0
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".caf")

    init() {
        super.init(style: .insetGrouped)
        self.title = "Voice Changer"
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.close))
        self.toggle.isOn = self.options.enabled
        self.toggle.addTarget(self, action: #selector(self.enable), for: .valueChanged)
        NotificationCenter.default.addObserver(self, selector: #selector(self.interrupted(_:)), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(self.interrupted(_:)), name: AVAudioSession.interruptionNotification, object: nil)
    }

    @objc private func close() { self.dismiss(animated: true) }
    @objc private func enable() { self.options.enabled = self.toggle.isOn; self.options.save() }
    @objc private func interrupted(_ note: Notification) { if self.busy { self.stop() } }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        self.stop()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 4 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return [1, 1, GhostVoice.presets.count, 4][section]
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return [nil, "Проверка звука", "Эффект", "Точная настройка"][section]
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch section {
        case 0: return "Действует на новые голосовые сообщения на этом устройстве. Звонки и видеосообщения не меняются."
        case 1: return "Скажите несколько слов за 4 секунды. Запись проиграется с выбранным эффектом и будет удалена. Проба работает и при выключенном переключателе."
        default: return nil
        }
    }

    override func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return indexPath.section == 3 ? 100 : 52
    }

    private func valueTitle(_ i: Int) -> String {
        let captions = ["Pitch", "Formant", "Bass", "Интенсивность"]
        let units = [" полут.", " полут.", " дБ", "%"]
        return "\(captions[i]) · \(self.options.values[i])\(units[i])"
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        var content = cell.defaultContentConfiguration()
        let row = indexPath.row
        switch indexPath.section {
        case 0:
            content.text = "Изменять голос"
            cell.accessoryView = self.toggle
            cell.selectionStyle = .none
        case 1:
            content.text = self.busy ? "Остановить пробу" : "Записать и прослушать"
            content.textProperties.color = self.busy ? .systemRed : self.view.tintColor
        case 2:
            content.text = GhostVoice.presets[row]
            if row == self.options.index { cell.accessoryType = .checkmark }
        default:
            let title = UILabel()
            title.font = .monospacedDigitSystemFont(ofSize: 16, weight: .regular)
            title.text = self.valueTitle(row)
            let slider = UISlider()
            slider.minimumValue = Float(GhostVoice.limits[row].lowerBound)
            slider.maximumValue = Float(GhostVoice.limits[row].upperBound)
            slider.value = Float(self.options.values[row])
            slider.accessibilityLabel = title.text
            slider.addAction(UIAction { [weak self, weak slider, weak title] _ in
                guard let self, let slider else { return }
                let value = Int(slider.value.rounded())
                if self.options.values[row] == value { return }
                self.options.values[row] = value
                title?.text = self.valueTitle(row)
                self.options.save()
            }, for: .valueChanged)
            let stack = UIStackView(arrangedSubviews: [title, slider])
            stack.axis = .vertical
            stack.translatesAutoresizingMaskIntoConstraints = false
            cell.contentView.addSubview(stack)
            let guide = cell.contentView.layoutMarginsGuide
            NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: guide.leadingAnchor), stack.trailingAnchor.constraint(equalTo: guide.trailingAnchor), stack.topAnchor.constraint(equalTo: guide.topAnchor), stack.bottomAnchor.constraint(equalTo: guide.bottomAnchor), slider.heightAnchor.constraint(equalToConstant: 44)])
            cell.selectionStyle = .none
            return cell
        }
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 2 {
            self.options.select(indexPath.row)
            self.options.save()
            self.tableView.reloadData()
        } else if indexPath.section == 1 {
            if self.busy { self.stop(); return }
            self.busy = true
            self.tableView.reloadData()
            let id = self.generation
            let completion: (Bool) -> Void = { [weak self] granted in
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.generation == id else { return }
                    if granted { self.record() } else { self.stop("Разрешите доступ к микрофону в настройках iPhone.") }
                }
            }
            if #available(iOS 17, *) {
                AVAudioApplication.requestRecordPermission(completionHandler: completion)
            } else {
                AVAudioSession.sharedInstance().requestRecordPermission(completion)
            }
        }
    }

    private func record() {
        let session = AVAudioSession.sharedInstance()
        guard session.isInputAvailable, session.category != .record, session.category != .playAndRecord else {
            self.stop("Микрофон недоступен или уже используется.")
            return
        }
        self.previous = (session.category, session.mode, session.categoryOptions)
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            let recorder = try AVAudioRecorder(url: self.file, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48000.0,
                AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false
            ])
            recorder.delegate = self
            self.recorder = recorder
            if !recorder.record(forDuration: 4) { self.stop("Не удалось начать запись.") }
        } catch { self.stop("Не удалось включить микрофон.") }
    }

    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        guard recorder === self.recorder else { return }
        guard flag else { self.stop("Не удалось записать звук."); return }
        self.recorder = nil
        let id = self.generation
        let file = self.file
        let options = self.options
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let sound = try? Self.render(file, options: options)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == id else { return }
                guard let sound, let player = try? AVAudioPlayer(data: sound) else { self.stop("Не удалось обработать звук."); return }
                self.player = player
                player.delegate = self
                if !player.play() { self.stop("Не удалось воспроизвести пробу.") }
            }
        }
    }

    nonisolated private static func render(_ url: URL, options: GhostVoice) throws -> Data? {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatInt16, interleaved: false)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 960),
              let processor = GhostVoiceProcessor(options) else { return nil }
        var pcm = Data()
        let collect: (UnsafePointer<Int16>) -> Void = { pcm.append(UnsafeRawPointer($0).assumingMemoryBound(to: UInt8.self), count: 1920) }
        for _ in 0 ..< 201 {
            try file.read(into: buffer, frameCount: 960)
            guard buffer.frameLength == 960, let ptr = buffer.int16ChannelData?[0] else { break }
            if options.values[3] == 0 { collect(ptr) } else { try processor.push(ptr, emit: collect) }
        }
        try processor.finish(collect)
        guard !pcm.isEmpty else { return nil }
        var wav = Data("RIFF".utf8)
        func word(_ v: UInt32) {
            var value = v.littleEndian
            withUnsafeBytes(of: &value) { wav.append(contentsOf: $0) }
        }
        word(UInt32(pcm.count + 36))
        wav.append(Data("WAVEfmt ".utf8))
        word(16); word(0x00010001); word(48000); word(96000); word(0x00100002)
        wav.append(Data("data".utf8))
        word(UInt32(pcm.count))
        wav.append(pcm)
        return wav
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if player === self.player { self.stop() }
    }

    private func stop(_ error: String? = nil) {
        self.generation += 1
        self.recorder?.delegate = nil
        self.recorder?.stop()
        self.recorder = nil
        self.player?.stop()
        self.player = nil
        try? FileManager.default.removeItem(at: self.file)
        if let previous = self.previous {
            self.previous = nil
            let session = AVAudioSession.sharedInstance()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            try? session.setCategory(previous.0, mode: previous.1, options: previous.2)
        }
        self.busy = false
        self.tableView.reloadData()
        if let error {
            let alert = UIAlertController(title: "Voice Changer", message: error, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "ОК", style: .default))
            self.present(alert, animated: true)
        }
    }
}
