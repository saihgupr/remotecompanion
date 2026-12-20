import AppKit
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let storage = RCStorage()
    private var mainWindowController: RCMainWindowController?
    private var queuedPrompt: String?
    private var didFinishLaunching = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Regular Dock/window app — no menu bar item, no background daemon.
        NSApp.setActivationPolicy(.regular)
        let cliRequest = RCLaunchParser.parse(arguments: CommandLine.arguments)
        if let prompt = cliRequest.prompt {
            queuedPrompt = prompt
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        didFinishLaunching = true
        buildMainMenu()

        let initialPrompt = queuedPrompt
        queuedPrompt = nil

        let controller = RCMainWindowController(storage: storage, initialPrompt: initialPrompt)
        mainWindowController = controller
        controller.showWindow(nil)
        controller.focusWindow()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            guard let request = RCLaunchParser.parse(url: url) else { continue }
            if didFinishLaunching, let controller = mainWindowController {
                if let prompt = request.prompt {
                    controller.handleExternalPrompt(prompt)
                } else {
                    controller.focusWindow()
                }
            } else {
                queuedPrompt = request.prompt ?? queuedPrompt
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            mainWindowController?.showWindow(nil)
        }
        mainWindowController?.focusWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    // MARK: - Menu Actions

    @objc private func menuNewChat() {
        mainWindowController?.newChat()
    }

    @objc private func menuOpenSettings() {
        mainWindowController?.openSettings()
    }

    @objc private func menuCopyTranscript() {
        mainWindowController?.copyTranscript()
    }

    @objc private func menuRevealDataFolder() {
        mainWindowController?.revealDataFolder()
    }

    @objc private func menuToggleSidebar() {
        mainWindowController?.toggleSidebar()
    }

    // MARK: - Standard macOS Menu Bar

    private func buildMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About \(RCConstants.appName)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide \(RCConstants.appName)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = NSMenuItem(title: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthers)
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit \(RCConstants.appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // File menu
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        let newChatItem = NSMenuItem(title: "New Chat", action: #selector(menuNewChat), keyEquivalent: "n")
        newChatItem.target = self
        fileMenu.addItem(newChatItem)
        let revealItem = NSMenuItem(title: "Reveal Data Folder", action: #selector(menuRevealDataFolder), keyEquivalent: "")
        revealItem.target = self
        fileMenu.addItem(revealItem)
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // Edit menu
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        let copyTranscriptItem = NSMenuItem(title: "Copy Transcript", action: #selector(menuCopyTranscript), keyEquivalent: "C")
        copyTranscriptItem.keyEquivalentModifierMask = [.command, .shift]
        copyTranscriptItem.target = self
        editMenu.addItem(copyTranscriptItem)
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // View menu
        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        let toggleSidebarItem = NSMenuItem(title: "Toggle Sidebar", action: #selector(menuToggleSidebar), keyEquivalent: "s")
        toggleSidebarItem.keyEquivalentModifierMask = [.command, .control]
        toggleSidebarItem.target = self
        viewMenu.addItem(toggleSidebarItem)
        let fullScreenItem = NSMenuItem(title: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fullScreenItem.keyEquivalentModifierMask = [.command, .control]
        viewMenu.addItem(fullScreenItem)
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        // Window menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }
}
