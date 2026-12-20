import Foundation
import UIKit
import Display
import AccountContext
import SwiftSignalKit
import TelegramCore
import SettingsUI
import PeerInfoStoryGridScreen
import CallListUI
import PassportUI
import AccountUtils
import OverlayStatusController
import PremiumUI
import TelegramPresentationData
import PresentationDataUtils
import PasswordSetupUI
import InstantPageCache
import WalletContext
import UndoUI

extension PeerInfoScreenNode {
    func openSettings(section: PeerInfoSettingsSection) {
        let push: (ViewController) -> Void = { [weak self] c in
            guard let strongSelf = self, let navigationController = strongSelf.controller?.navigationController as? NavigationController else {
                return
            }
            
            if strongSelf.isMyProfile {
                navigationController.pushViewController(c)
            } else {
                var updatedControllers = navigationController.viewControllers
                for controller in navigationController.viewControllers.reversed() {
                    if controller !== strongSelf && !(controller is TabBarController) {
                        updatedControllers.removeLast()
                    } else {
                        break
                    }
                }
                updatedControllers.append(c)
                
                var animated = true
                if let validLayout = strongSelf.validLayout?.0, case .regular = validLayout.metrics.widthClass {
                    switch c.navigationPresentation {
                    case .default, .master:
                        animated = false
                    case .modal, .flatModal, .standaloneModal, .standaloneFlatModal, .modalInLargeLayout, .modalInCompactLayout:
                        break
                    }
                }
                navigationController.setViewControllers(updatedControllers, animated: animated)
            }
        }
        switch section {
        case .avatar:
            self.controller?.openAvatarForEditing()
        case .edit:
            self.performNavigationButtonAction?(.edit, nil, nil)
        case .proxy:
            self.controller?.push(proxySettingsController(context: self.context))
        case .profile:
            self.controller?.push(PeerInfoScreenImpl(
                context: self.context,
                updatedPresentationData: self.controller?.updatedPresentationData,
                peerId: self.context.account.peerId,
                avatarInitiallyExpanded: false,
                isOpenedFromChat: false,
                reactionSourceMessageId: nil,
                callMessages: [],
                isMyProfile: true,
                profileGiftsContext: self.data?.profileGiftsContext
            ))
        case .stories:
            push(PeerInfoStoryGridScreen(context: self.context, peerId: self.context.account.peerId, scope: .saved))
        case .savedMessages:
            let _ = (self.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: self.context.account.peerId))
            |> deliverOnMainQueue).startStandalone(next: { [weak self] peer in
                guard let self, let peer = peer else {
                    return
                }
                if let controller = self.controller, let navigationController = controller.navigationController as? NavigationController {
                    self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer)))
                }
            })
        case .recentCalls:
            push(CallListController(context: context, mode: .navigation))
        case .devices:
            let _ = (self.activeSessionsContextAndCount.get()
            |> take(1)
            |> deliverOnMainQueue).startStandalone(next: { [weak self] activeSessionsContextAndCount in
                if let strongSelf = self, let activeSessionsContextAndCount = activeSessionsContextAndCount {
                    let (activeSessionsContext, _, webSessionsContext) = activeSessionsContextAndCount
                    push(recentSessionsController(context: strongSelf.context, activeSessionsContext: activeSessionsContext, webSessionsContext: webSessionsContext, websitesOnly: false))
                }
            })
        case .chatFolders:
            let controller = self.context.sharedContext.makeFilterSettingsController(context: self.context, modal: false, scrollToTags: false, dismissed: nil)
            push(controller)
        case .notificationsAndSounds:
            if let settings = self.data?.globalSettings {
                push(notificationsAndSoundsController(context: self.context, exceptionsList: settings.notificationExceptions))
            }
        case .privacyAndSecurity:
            if let settings = self.data?.globalSettings {
                let _ = (combineLatest(self.blockedPeers.get(), self.hasTwoStepAuth.get())
                |> take(1)
                |> deliverOnMainQueue).startStandalone(next: { [weak self] blockedPeersContext, hasTwoStepAuth in
                    if let strongSelf = self {
                        let loginEmailPattern = strongSelf.twoStepAuthData.get() |> map { data -> String? in
                            return data?.loginEmailPattern
                        }
                        push(privacyAndSecurityController(context: strongSelf.context, initialSettings: settings.privacySettings, updatedSettings: { [weak self] settings in
                            self?.privacySettings.set(.single(settings))
                        }, updatedBlockedPeers: { [weak self] blockedPeersContext in
                            self?.blockedPeers.set(.single(blockedPeersContext))
                        }, updatedHasTwoStepAuth: { [weak self] hasTwoStepAuthValue in
                            self?.hasTwoStepAuth.set(.single(hasTwoStepAuthValue))
                        }, focusOnItemTag: nil, activeSessionsContext: settings.activeSessionsContext, webSessionsContext: settings.webSessionsContext, blockedPeersContext: blockedPeersContext, hasTwoStepAuth: hasTwoStepAuth, loginEmailPattern: loginEmailPattern, updatedTwoStepAuthData: { [weak self] in
                            if let strongSelf = self {
                                strongSelf.twoStepAuthData.set(
                                    strongSelf.context.engine.auth.twoStepAuthData()
                                    |> map(Optional.init)
                                    |> `catch` { _ -> Signal<TwoStepAuthData?, NoError> in
                                        return .single(nil)
                                    }
                                )
                            }
                        }, requestPublicPhotoSetup: { [weak self] completion in
                            if let self {
                                self.controller?.openAvatarForEditing(mode: .fallback, completion: completion)
                            }
                        }, requestPublicPhotoRemove: { [weak self] completion in
                            if let self {
                                self.controller?.openAvatarRemoval(mode: .fallback, completion: completion)
                            }
                        }))
                    }
                })
            }
        case .passwordSetup:
            DispatchQueue.main.asyncAfter(deadline: DispatchTime.now() + 0.6, execute: { [weak self] in
                guard let self else {
                    return
                }
                let _ = self.context.engine.notices.dismissServerProvidedSuggestion(suggestion: ServerProvidedSuggestion.setupPassword.id).startStandalone()
            })
            
            let controller = self.context.sharedContext.makeSetupTwoFactorAuthController(context: self.context)
            push(controller)
        case .dataAndStorage:
            push(dataAndStorageController(context: self.context))
        case .appearance:
            push(themeSettingsController(context: self.context))
        case .language:
            push(LocalizationListController(context: self.context))
        case .premium:
            let controller = self.context.sharedContext.makePremiumIntroController(context: self.context, source: .settings, forceDark: false, dismissed: nil)
            self.controller?.push(controller)
        case .premiumGift:
            guard let controller = self.controller, !controller.presentAccountFrozenInfoIfNeeded() else {
                return
            }
            let _ = (self.context.account.stateManager.contactBirthdays
            |> take(1)
            |> deliverOnMainQueue).start(next: { [weak self] birthdays in
                guard let self else {
                    return
                }
                let giftsController = self.context.sharedContext.makePremiumGiftController(context: self.context, source: .settings(birthdays), completion: nil)
                self.controller?.push(giftsController)
            })
        case .stickers:
            if let settings = self.data?.globalSettings {
                push(installedStickerPacksController(context: self.context, mode: .general, archivedPacks: settings.archivedStickerPacks, updatedPacks: { [weak self] packs in
                    self?.archivedPacks.set(.single(packs))
                }))
            }
        case .passport:
            self.controller?.push(SecureIdAuthController(context: self.context, mode: .list))
        case .watch:
            push(watchSettingsController(context: self.context))
        case .support:
            let supportPeer = Promise<EnginePeer.Id?>()
            supportPeer.set(context.engine.peers.supportPeerId())
            
            self.controller?.present(textAlertController(context: self.context, updatedPresentationData: self.controller?.updatedPresentationData, title: nil, text: self.presentationData.strings.Settings_FAQ_Intro, actions: [
                TextAlertAction(type: .genericAction, title: presentationData.strings.Settings_FAQ_Button, action: { [weak self] in
                    self?.openFaq()
                }), TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: { [weak self] in
                    guard let self else {
                        return
                    }
                    self.supportPeerDisposable.set((supportPeer.get() |> take(1) |> deliverOnMainQueue).startStrict(next: { [weak self] peerId in
                        if let strongSelf = self, let peerId = peerId {
                            push(strongSelf.context.sharedContext.makeChatController(context: strongSelf.context, chatLocation: .peer(id: peerId), subject: nil, botStart: nil, mode: .standard(.default), params: nil))
                        }
                    }))
                })]), in: .window(.root))
        case .faq:
            self.openFaq()
        case .tips:
            self.openTips()
        case .phoneNumber:
            guard let controller = self.controller, !controller.presentAccountFrozenInfoIfNeeded() else {
                return
            }
            if case let .user(user) = self.data?.peer, let phoneNumber = user.phone {
                let introController = PrivacyIntroController(context: self.context, mode: .changePhoneNumber(phoneNumber), proceedAction: { [weak self] in
                    if let strongSelf = self, let navigationController = strongSelf.controller?.navigationController as? NavigationController {
                        navigationController.replaceTopController(ChangePhoneNumberController(context: strongSelf.context), animated: true)
                    }
                })
                push(introController)
            }
        case .username:
            guard let controller = self.controller, !controller.presentAccountFrozenInfoIfNeeded() else {
                return
            }
            push(usernameSetupController(context: self.context))
        case .addAccount:
            let _ = (activeAccountsAndPeers(context: context)
            |> take(1)
            |> deliverOnMainQueue
            ).startStandalone(next: { [weak self] accountAndPeer, accountsAndPeers in
                guard let strongSelf = self else {
                    return
                }
                var maximumAvailableAccounts: Int = 3
                if accountAndPeer?.1.isPremium == true && !strongSelf.context.account.testingEnvironment {
                    maximumAvailableAccounts = 4
                }
                var count: Int = 1
                for (accountContext, peer, _) in accountsAndPeers {
                    if !accountContext.account.testingEnvironment {
                        if peer.isPremium {
                            maximumAvailableAccounts = 4
                        }
                        count += 1
                    }
                }
                
                if count >= maximumAvailableAccounts {
                    var replaceImpl: ((ViewController) -> Void)?
                    let controller = PremiumLimitScreen(context: strongSelf.context, subject: .accounts, count: Int32(count), action: {
                        let controller = PremiumIntroScreen(context: strongSelf.context, source: .accounts)
                        replaceImpl?(controller)
                        return true
                    })
                    replaceImpl = { [weak controller] c in
                        controller?.replace(with: c)
                    }
                    if let navigationController = strongSelf.context.sharedContext.mainWindow?.viewController as? NavigationController {
                        navigationController.pushViewController(controller)
                    }
                } else {
                    strongSelf.context.sharedContext.beginNewAuth(testingEnvironment: strongSelf.context.account.testingEnvironment)
                }
            })
        case .logout:
            if case let .user(user) = self.data?.peer, let phoneNumber = user.phone {
                if let controller = self.controller, let navigationController = controller.navigationController as? NavigationController {
                    self.controller?.push(logoutOptionsController(context: self.context, navigationController: navigationController, canAddAccounts: true, phoneNumber: phoneNumber))
                }
            }
        case .rememberPassword:
            let context = self.context
            let controller = TwoFactorDataInputScreen(sharedContext: self.context.sharedContext, engine: .authorized(self.context.engine), mode: .rememberPassword(doneText: self.presentationData.strings.TwoFactorSetup_Done_Action), stateUpdated: { _ in
            }, presentation: .modalInLargeLayout)
            controller.twoStepAuthSettingsController = { configuration in
                return twoStepVerificationUnlockSettingsController(context: context, mode: .access(intro: false, data: .single(TwoStepVerificationUnlockSettingsControllerData.access(configuration: TwoStepVerificationAccessConfiguration(configuration: configuration, password: nil)))))
            }
            controller.passwordRemembered = {
                let _ = context.engine.notices.dismissServerProvidedSuggestion(suggestion: ServerProvidedSuggestion.validatePassword.id).startStandalone()
            }
            push(controller)
        case .emojiStatus:
            self.headerNode.invokeDisplayPremiumIntro()
        case .profileColor:
            self.interaction.editingOpenNameColorSetup()
        case .powerSaving:
            push(energySavingSettingsScreen(context: self.context))
        case .businessSetup:
            guard let controller = self.controller, !controller.presentAccountFrozenInfoIfNeeded() else {
                return
            }
            push(self.context.sharedContext.makeBusinessSetupScreen(context: self.context))
        case .premiumManagement:
            guard let controller = self.controller else {
                return
            }
            let premiumConfiguration = PremiumConfiguration.with(appConfiguration: self.context.currentAppConfiguration.with { $0 })
            let url = premiumConfiguration.subscriptionManagementUrl
            guard !url.isEmpty else {
                return
            }
            self.context.sharedContext.openExternalUrl(context: self.context, urlContext: .generic, url: url, forceExternal: !url.hasPrefix("tg://") && !url.contains("?start="), presentationData: self.context.sharedContext.currentPresentationData.with({$0}), navigationController: controller.navigationController as? NavigationController, dismissInput: {})
        case .ghostVoice:
            guard let controller = self.controller else { return }
            let sheet = UINavigationController(rootViewController: GhostVoiceController())
            sheet.view.tintColor = self.presentationData.theme.list.itemAccentColor
            sheet.overrideUserInterfaceStyle = self.presentationData.theme.overallDarkAppearance ? .dark : .light
            controller.present(sheet, animated: true)
        case .ghostInterface:
            guard let controller = self.controller else { return }
            let editor = GhostInterfaceController()
            let navigation = UINavigationController(rootViewController: editor)
            navigation.view.tintColor = self.presentationData.theme.list.itemAccentColor
            navigation.overrideUserInterfaceStyle = self.presentationData.theme.overallDarkAppearance ? .dark : .light
            controller.present(navigation, animated: true)
        case .studioCatalog:
            guard let controller = self.controller else { return }
            controller.present(UINavigationController(rootViewController: StudioCatalogController()), animated: true)
        case .ghostGramSnow:
            guard let controller = self.controller else { return }
            let accountId = self.context.account.peerId.toInt64()
            let settings = GhostGramSnowControlsController(accountId: accountId, changed: { [weak self] in
                guard let self else { return }
                self.updatePresentationData(self.presentationData)
            })
            controller.present(UINavigationController(rootViewController: settings), animated: true)
        case .ghostGramStreaks:
            guard let controller = self.controller else { return }
            let accountId = self.context.account.peerId.toInt64()
            let enabled = GhostGramStreakSettings.isEnabled(accountId: accountId)
            let alert = UIAlertController(title: "Огоньки GhostGram", message: "Удерживай название личного чата, чтобы настроить огонёк.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            alert.addAction(UIAlertAction(title: enabled ? "Выключить" : "Включить", style: .default, handler: { [weak self] _ in
                GhostGramStreakSettings.setEnabled(!enabled, accountId: accountId)
                guard let self else { return }
                self.updatePresentationData(self.presentationData)
            }))
            controller.present(alert, animated: true)
        case .stars:
            if DemoWallet.isEnabled, let controller = self.controller {
                presentDemoWalletEditor(controller: controller, accountId: self.context.account.peerId.toInt64(), syncAccountId: self.context.account.peerId.id._internalGetInt64Value(), completion: { [weak self] in
                    guard let self else { return }
                    self.updatePresentationData(self.presentationData)
                })
                return
            }
            if let starsContext = self.controller?.starsContext {
                push(self.context.sharedContext.makeStarsTransactionsScreen(context: self.context, starsContext: starsContext))
            }
        case .ton:
            if DemoWallet.isEnabled, let controller = self.controller {
                presentDemoWalletEditor(controller: controller, accountId: self.context.account.peerId.toInt64(), syncAccountId: self.context.account.peerId.id._internalGetInt64Value(), completion: { [weak self] in
                    guard let self else { return }
                    self.updatePresentationData(self.presentationData)
                })
                return
            }
            if let tonContext = self.controller?.tonContext {
                push(self.context.sharedContext.makeStarsTransactionsScreen(context: self.context, starsContext: tonContext))
            }
        case .wallet:
            guard WalletConfiguration.with(appConfiguration: self.context.currentAppConfiguration.with { $0 }).isAvailable else {
                self.controller?.present(UndoOverlayController(presentationData: self.presentationData, content: .info(title: nil, text: self.presentationData.strings.Wallet_Unavailable, timeout: nil, customUndoText: nil), action: { _ in return false }), in: .window(.root))
                return
            }
            push(self.context.sharedContext.makeWalletScreen(context: self.context))
        }
    }

    func setupFaqIfNeeded() {
        if !self.didSetCachedFaq {
            self.cachedFaq.set(.single(nil) |> then(cachedFaqInstantPage(context: self.context) |> map(Optional.init)))
            self.didSetCachedFaq = true
        }
    }
    
    func openFaq(anchor: String? = nil) {
        self.setupFaqIfNeeded()
        
        let presentationData = self.presentationData
        let progressSignal = Signal<Never, NoError> { [weak self] subscriber in
            let controller = OverlayStatusController(theme: presentationData.theme, type: .loading(cancelled: nil))
            self?.controller?.present(controller, in: .window(.root))
            return ActionDisposable { [weak controller] in
                Queue.mainQueue().async() {
                    controller?.dismiss()
                }
            }
        }
        |> runOn(Queue.mainQueue())
        |> delay(0.15, queue: Queue.mainQueue())
        let progressDisposable = progressSignal.start()
        
        let _ = (self.cachedFaq.get()
        |> filter { $0 != nil }
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] resolvedUrl in
            progressDisposable.dispose()

            if let strongSelf = self, let resolvedUrl = resolvedUrl {
                var resolvedUrl = resolvedUrl
                if case let .instantView(webPage, _) = resolvedUrl, let customAnchor = anchor {
                    resolvedUrl = .instantView(webPage, customAnchor)
                }
                strongSelf.context.sharedContext.openResolvedUrl(resolvedUrl, context: strongSelf.context, urlContext: .generic, navigationController: strongSelf.controller?.navigationController as? NavigationController, forceExternal: false, forceUpdate: false, openPeer: { peer, navigation in
                }, sendFile: nil, sendSticker: nil, sendEmoji: nil, requestMessageActionUrlAuth: nil, joinVoiceChat: nil, present: { [weak self] controller, arguments in
                    self?.controller?.push(controller)
                }, dismissInput: {}, contentContext: nil, progress: nil, completion: nil)
            }
        })
    }
    
    private func openTips() {
        let controller = OverlayStatusController(theme: self.presentationData.theme, type: .loading(cancelled: nil))
        self.controller?.present(controller, in: .window(.root))
        
        let context = self.context
        let navigationController = self.controller?.navigationController as? NavigationController
        self.tipsPeerDisposable.set((self.context.engine.peers.resolvePeerByName(name: self.presentationData.strings.Settings_TipsUsername, referrer: nil)
        |> mapToSignal { result -> Signal<EnginePeer?, NoError> in
            guard case let .result(result) = result else {
                return .complete()
            }
            return .single(result)
        }
        |> deliverOnMainQueue).startStrict(next: { [weak controller] peer in
            controller?.dismiss()
            if let peer = peer, let navigationController = navigationController {
                context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer)))
            }
        }))
    }
}

private final class GhostGramSnowControlsController: UITableViewController {
    private struct SliderOption {
        let title: String
        let path: WritableKeyPath<GhostGramSnowSettings.Options, Double>
        let minimum: Float
    }

    private let accountId: Int64
    private let changed: () -> Void
    private var options: GhostGramSnowSettings.Options
    private let sliders: [SliderOption] = [
        SliderOption(title: "Плотность", path: \.density, minimum: 0),
        SliderOption(title: "Размер снежинок", path: \.size, minimum: 0),
        SliderOption(title: "Скорость падения", path: \.speed, minimum: 0),
        SliderOption(title: "Ветер", path: \.wind, minimum: -1),
        SliderOption(title: "Прозрачность", path: \.opacity, minimum: 0),
        SliderOption(title: "Глубина", path: \.depth, minimum: 0),
        SliderOption(title: "Разброс и вращение", path: \.flutter, minimum: 0)
    ]

    init(accountId: Int64, changed: @escaping () -> Void) {
        self.accountId = accountId
        self.changed = changed
        self.options = GhostGramSnowSettings.options(accountId: accountId)
        super.init(style: .insetGrouped)
        self.title = "Снег в чатах"
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.close))
        self.tableView.allowsSelection = false
    }

    override func numberOfSections(in tableView: UITableView) -> Int { return 4 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return [2, self.sliders.count, 2, 3][section]
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return ["Снег", "Движение и вид", "Снежинки", "Управление"][section]
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 0 { return "Поверх обоев, под сообщениями. Изменения применяются сразу." }
        if section == 3 { return "При «Уменьшении движения» снег виден без анимации. Движение можно разрешить отдельным переключателем." }
        return nil
    }

    override func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return indexPath.section == 1 ? 78 : 58
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        if indexPath.section == 0 && indexPath.row == 0 {
            cell.textLabel?.text = "Включить снег"
            let control = UISwitch()
            control.isOn = self.options.enabled
            control.addTarget(self, action: #selector(self.enabledChanged(_:)), for: .valueChanged)
            cell.accessoryView = control
        } else if indexPath.section == 0 {
            let control = UISegmentedControl(items: ["Тихий", "Зимний", "Снегопад"])
            control.selectedSegmentIndex = UISegmentedControl.noSegment
            control.addTarget(self, action: #selector(self.presetChanged(_:)), for: .valueChanged)
            self.embed(control, in: cell)
        } else if indexPath.section == 1 {
            let option = self.sliders[indexPath.row]
            let label = UILabel()
            label.font = .preferredFont(forTextStyle: .subheadline)
            label.tag = 100
            let value = self.options[keyPath: option.path]
            label.text = option.title + " · " + String(Int((value * 100).rounded())) + "%"
            let slider = UISlider()
            slider.minimumValue = option.minimum
            slider.maximumValue = 1
            slider.value = Float(value)
            slider.tag = indexPath.row
            slider.addTarget(self, action: #selector(self.sliderChanged(_:)), for: .valueChanged)
            let stack = UIStackView(arrangedSubviews: [label, slider])
            stack.axis = .vertical
            stack.spacing = 5
            self.embed(stack, in: cell)
        } else if indexPath.section == 2 {
            let control = UISegmentedControl(items: indexPath.row == 0 ? ["Кружки", "Снежинки"] : ["Белый", "Ледяной", "Тёплый"])
            control.tag = indexPath.row
            control.selectedSegmentIndex = indexPath.row == 0 ? self.options.style : self.options.color
            control.addTarget(self, action: #selector(self.styleChanged(_:)), for: .valueChanged)
            self.embed(control, in: cell)
        } else if indexPath.row == 0 {
            cell.textLabel?.text = "Экономия энергии"
            let control = UISwitch()
            control.isOn = self.options.saveEnergy
            control.addTarget(self, action: #selector(self.energyChanged(_:)), for: .valueChanged)
            cell.accessoryView = control
        } else if indexPath.row == 1 {
            cell.textLabel?.text = "Анимация при уменьшении движения"
            cell.textLabel?.font = .preferredFont(forTextStyle: .subheadline)
            cell.textLabel?.numberOfLines = 2
            let control = UISwitch()
            control.isOn = self.options.animateWithReducedMotion == true
            control.addTarget(self, action: #selector(self.reducedMotionChanged(_:)), for: .valueChanged)
            cell.accessoryView = control
        } else {
            let button = UIButton(type: .system)
            button.setTitle("Сбросить настройки снега", for: .normal)
            button.addTarget(self, action: #selector(self.reset), for: .touchUpInside)
            self.embed(button, in: cell)
        }
        return cell
    }

    private func embed(_ control: UIView, in cell: UITableViewCell) {
        control.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(control)
        NSLayoutConstraint.activate([
            control.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16),
            control.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -16),
            control.centerYAnchor.constraint(equalTo: cell.contentView.centerYAnchor)
        ])
    }

    private func save() {
        GhostGramSnowSettings.setOptions(self.options, accountId: self.accountId)
        self.changed()
    }

    @objc private func enabledChanged(_ control: UISwitch) {
        self.options.enabled = control.isOn
        self.save()
    }

    @objc private func energyChanged(_ control: UISwitch) {
        self.options.saveEnergy = control.isOn
        self.save()
    }

    @objc private func reducedMotionChanged(_ control: UISwitch) {
        self.options.animateWithReducedMotion = control.isOn
        self.save()
    }

    @objc private func sliderChanged(_ control: UISlider) {
        let option = self.sliders[control.tag]
        self.options[keyPath: option.path] = Double(control.value)
        if let label = control.superview?.viewWithTag(100) as? UILabel {
            label.text = option.title + " · " + String(Int((control.value * 100).rounded())) + "%"
        }
        self.save()
    }

    @objc private func styleChanged(_ control: UISegmentedControl) {
        if control.tag == 0 { self.options.style = control.selectedSegmentIndex }
        else { self.options.color = control.selectedSegmentIndex }
        self.save()
    }

    @objc private func presetChanged(_ control: UISegmentedControl) {
        self.options = GhostGramSnowSettings.Options()
        self.options.density = [0.2, 0.45, 0.8][control.selectedSegmentIndex]
        self.options.speed = [0.2, 0.35, 0.6][control.selectedSegmentIndex]
        self.options.wind = [0.03, 0.12, 0.3][control.selectedSegmentIndex]
        self.save()
        self.tableView.reloadData()
    }

    @objc private func reset() {
        self.options = GhostGramSnowSettings.Options()
        self.save()
        self.tableView.reloadData()
    }

    @objc private func close() { self.dismiss(animated: true) }
}
