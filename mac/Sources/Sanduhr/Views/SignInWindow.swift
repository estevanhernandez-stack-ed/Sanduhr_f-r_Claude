import AppKit
import SwiftUI
import WebKit

/// How a sign-in window ended.
enum SignInResult: Equatable {
    /// claude.ai set a session: save it to the account and drop it.
    case signedIn(ClaudeSignIn.Captured)
    /// The person chose to paste a key instead.
    case pasteInstead
    /// Closed without signing in.
    case cancelled
}

/// The embedded "Sign in to Claude" window (item 62), Windows' SignInWindow on WebKit.
///
/// claude.ai's real login (email code, Google, Apple) in a `WKWebView` whose cookie store is
/// non-persistent: it starts empty and is gone when the window closes, so nothing from the web
/// view stays on this Mac and the only thing kept is the captured key, which the caller saves to
/// the account's Keychain slot. The view presents itself as the Safari it is (a Chrome user agent
/// failed Cloudflare's human check), so its `cf_clearance` is bound to Safari and is not kept. No
/// key, cookie value or page content is logged.
///
/// Continue with Google finishes here (issue #357): Google's `window.open` popup gets a small
/// window of its own, built from the configuration WebKit passes in, so it shares the process pool
/// and cookie store and keeps `window.opener` to hand the result back to claude.ai. When Google
/// closes it, the cookie check finds the session as usual. A Google page that sits blank is
/// covered by a panel that leads to the browser and a pasted key; paste stays as the way out at
/// the bottom of the window.
@MainActor
final class SignInWindowController: NSObject, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate {
    static let shared = SignInWindowController()

    private var window: NSWindow?
    private var webView: WKWebView?
    /// The sign-in popup's window and view, while one is open.
    private var popup: NSWindow?
    private var popupView: WKWebView?
    private var poll: Timer?
    private var loadTimer: Timer?
    private var blankCheck: Timer?
    private var continuation: CheckedContinuation<SignInResult, Never>?
    private let model = SignInModel()
    private var firstLoadDone = false

    /// The window is up.
    var isOpen: Bool { window != nil }

    /// Shows the window and waits for it to end. `account` names the account in the title
    /// ("Sign in to Claude: Work"); nil for a first or new account. One window at a time: a second
    /// call brings the open one forward and returns `.cancelled`.
    func run(account: String? = nil) async -> SignInResult {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return .cancelled
        }
        return await withCheckedContinuation { c in
            continuation = c
            open(account: account)
        }
    }

    private func open(account: String?) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.applicationNameForUserAgent = ClaudeSignIn.applicationName(
            safariVersion: ClaudeSignIn.installedSafariVersion())
        // network: claude-sign-in (the sign-in web view, with a throwaway cookie store)
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.setAccessibilityLabel("claude.ai sign-in")
        webView = web

        model.reset()
        firstLoadDone = false
        let chrome = SignInChrome(model: model, webView: web,
                                  onBack: { [weak self] in self?.backToChoices() },
                                  onPaste: { [weak self] in self?.finish(.pasteInstead) },
                                  onRetry: { [weak self] in self?.retry() })
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 720),
                         styleMask: [.titled, .closable, .resizable, .miniaturizable],
                         backing: .buffered, defer: false)
        w.title = account.map { "Sign in to Claude: \(AccountDisplay.label($0, mask: StreamerMode.shared.mask))" } ?? "Sign in to Claude" // streamer: masked — the account named in the window's title
        w.isReleasedWhenClosed = false
        w.minSize = NSSize(width: 420, height: 560)
        let host = NSHostingView(rootView: chrome)
        // The window keeps the size it opens at: left to SwiftUI, the web view's page height grew
        // it past the screen (seen on Google's sign-in, 2026-10-05).
        host.sizingOptions = []
        w.contentView = host
        w.delegate = self
        w.center()
        window = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)

        load()
    }

    private func load() {
        // network: claude-sign-in (loads claude.ai's login page)
        webView?.load(URLRequest(url: ClaudeSignIn.loginURL))
        poll?.invalidate()
        poll = Timer.scheduledTimer(withTimeInterval: ClaudeSignIn.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkCookies() }
        }
        loadTimer?.invalidate()
        loadTimer = Timer.scheduledTimer(withTimeInterval: ClaudeSignIn.loadTimeout, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.firstLoadDone else { return }
                self.model.error = "claude.ai didn't load in time. Check your connection and try again."
            }
        }
    }

    private func retry() {
        model.error = nil
        model.loading = true
        load()
    }

    private func backToChoices() {
        closePopup()
        model.googleBlank = false
        // network: claude-sign-in (loads claude.ai's login page)
        webView?.load(URLRequest(url: ClaudeSignIn.loginURL))
    }

    /// Looks in the window's cookie store for a session. Runs on every navigation and the poll.
    private func checkCookies() {
        guard let store = webView?.configuration.websiteDataStore.httpCookieStore else { return }
        store.getAllCookies { [weak self] cookies in
            let mapped = cookies.map { ClaudeSignIn.Cookie(name: $0.name, value: $0.value, domain: $0.domain) }
            guard let captured = ClaudeSignIn.capture(mapped) else { return }
            // The key only: this window's cf_clearance is bound to Safari, not the API's agent.
            let key = ClaudeSignIn.Captured(sessionKey: captured.sessionKey, cfClearance: nil)
            MainActor.assumeIsolated { self?.finish(.signedIn(key)) }
        }
    }

    /// Ends the sign-in once: hands the result back, stops every timer, drops the web view (and
    /// with it the non-persistent cookie store) and closes the window.
    private func finish(_ result: SignInResult) {
        guard let c = continuation else { return }
        continuation = nil
        poll?.invalidate(); poll = nil
        loadTimer?.invalidate(); loadTimer = nil
        blankCheck?.invalidate(); blankCheck = nil
        closePopup()
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        webView?.uiDelegate = nil
        webView = nil
        let w = window
        window = nil
        w?.delegate = nil
        w?.close()
        c.resume(returning: result)
    }

    // MARK: NSWindowDelegate

    /// The popup closing (by Google or by hand) leaves the sign-in running; the sign-in window
    /// closing ends it.
    func windowWillClose(_ notification: Notification) {
        if let popup, notification.object as? NSWindow === popup {
            closePopup(closingWindow: false)
        } else {
            finish(.cancelled)
        }
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView === self.webView, !firstLoadDone {
            firstLoadDone = true
            model.loading = false
        }
        pageChanged()
        if ClaudeSignIn.isGoogleSignIn(webView.url) { watchForBlank(webView) }
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        pageChanged()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        guard webView === self.webView, !firstLoadDone,
              (error as NSError).code != NSURLErrorCancelled else { return }
        model.loading = false
        model.error = "claude.ai didn't load. Check your connection and try again."
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        // A link the person clicks to somewhere other than a sign-in host (docs, a help article)
        // opens in the browser; redirects and frames always load, so the login flow never breaks.
        if navigationAction.navigationType == .linkActivated,
           navigationAction.targetFrame?.isMainFrame ?? true,
           let url = navigationAction.request.url, !ClaudeSignIn.staysInWindow(url) {
            // network: your-browser (a clicked link goes to the browser)
            if ClaudeSignIn.opensInBrowser(url) { NSWorkspace.shared.open(url) }
            return .cancel
        }
        return .allow
    }

    private func pageChanged() {
        model.onGoogle = ClaudeSignIn.isGoogleSignIn(webView?.url)
            || ClaudeSignIn.isGoogleSignIn(popupView?.url)
        if !model.onGoogle { model.googleBlank = false }
        checkCookies()
    }

    /// A loaded Google page gets a few seconds to draw. Still empty after that, the panel covers
    /// the window (a blank popup closes first, so the panel is what the person sees).
    private func watchForBlank(_ view: WKWebView) {
        blankCheck?.invalidate()
        blankCheck = Timer.scheduledTimer(withTimeInterval: ClaudeSignIn.blankGoogleWait, repeats: false) { [weak self, weak view] _ in
            MainActor.assumeIsolated {
                guard let view, ClaudeSignIn.isGoogleSignIn(view.url) else { return }
                view.evaluateJavaScript("document.body ? document.body.innerText.trim().length : 0") { value, _ in
                    let length = value as? Int
                    MainActor.assumeIsolated {
                        guard let self, ClaudeSignIn.pageLooksBlank(bodyTextLength: length),
                              ClaudeSignIn.isGoogleSignIn(view.url) else { return }
                        if view === self.popupView { self.closePopup() }
                        self.model.googleBlank = true
                    }
                }
            }
        }
    }

    /// Takes the popup down. `closingWindow` is false when its window is already closing.
    private func closePopup(closingWindow: Bool = true) {
        guard let p = popup else { return }
        popup = nil
        popupView?.stopLoading()
        popupView?.navigationDelegate = nil
        popupView?.uiDelegate = nil
        popupView = nil
        p.delegate = nil
        window?.removeChildWindow(p)
        if closingWindow { p.close() }
        model.onGoogle = ClaudeSignIn.isGoogleSignIn(webView?.url)
    }

    // MARK: WKUIDelegate

    /// A sign-in popup (`window.open`) gets a small window of its own, built from the configuration
    /// WebKit passes in so it keeps `window.opener` and the cookie store; WebKit loads its request.
    /// A popup to anywhere else opens in the default browser.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard ClaudeSignIn.popupStaysInWindow(navigationAction.request.url) else {
            if let url = navigationAction.request.url, ClaudeSignIn.opensInBrowser(url) {
                // network: your-browser (a popup to anywhere else goes to the browser)
                NSWorkspace.shared.open(url)
            }
            return nil
        }
        closePopup()
        // network: claude-sign-in (the sign-in popup, in the same cookie store)
        let child = WKWebView(frame: .zero, configuration: configuration)
        child.navigationDelegate = self
        child.uiDelegate = self
        child.setAccessibilityLabel("Sign-in popup")
        let width = max(windowFeatures.width?.doubleValue ?? 480, 400)
        let height = max(windowFeatures.height?.doubleValue ?? 640, 500)
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                         styleMask: [.titled, .closable, .resizable],
                         backing: .buffered, defer: false)
        w.title = window?.title ?? "Sign in to Claude" // streamer: notname — the sign-in page's own title
        w.isReleasedWhenClosed = false
        w.contentView = child
        w.delegate = self
        if let parent = window {
            let f = parent.frame
            w.setFrameOrigin(NSPoint(x: f.midX - width / 2, y: f.midY - height / 2))
            parent.addChildWindow(w, ordered: .above)
        } else {
            w.center()
        }
        popup = w
        popupView = child
        w.makeKeyAndOrderFront(nil)
        return child
    }

    /// Google's page calls `window.close()` when it hands the result back.
    func webViewDidClose(_ webView: WKWebView) {
        if webView === popupView { closePopup() }
    }
}

/// What the window's own parts show around the web view.
@MainActor
@Observable
final class SignInModel {
    var loading = true
    var error: String?
    /// The page or the popup is on Google's sign-in.
    var onGoogle = false
    /// A Google page sat blank: the panel covers the window.
    var googleBlank = false

    func reset() {
        loading = true
        error = nil
        onGoogle = false
        googleBlank = false
    }
}

/// The window: the Google notice above the page, the page, and the paste way out below.
private struct SignInChrome: View {
    var model: SignInModel
    let webView: WKWebView
    var onBack: () -> Void
    var onPaste: () -> Void
    var onRetry: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                WebViewHost(webView: webView)
                    .opacity(model.error == nil && !model.googleBlank ? 1 : 0)
                if model.googleBlank {
                    googlePanel
                } else if let error = model.error {
                    errorPanel(error)
                } else if model.loading {
                    ProgressView("Loading claude.ai…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.background)
                }
            }
            Divider()
            HStack(spacing: 8) {
                Text(model.onGoogle
                     ? "Google sign-in works here. If it stalls, paste a key instead."
                     : "Sanduhr keeps only the session key, in your Keychain.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Paste a Key Instead", action: onPaste)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    /// Over a Google page that sat blank. Google sign-in normally finishes in the popup; when it
    /// doesn't draw, the way in is the browser and a pasted key.
    private var googlePanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Google's sign-in didn't load here")
                .font(.title3.weight(.semibold))
            Text("The page stayed blank. Sign in in your browser and paste the session key instead:")
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                step(1, "Open claude.ai in your browser and sign in with Google.")
                step(2, "Open the developer tools: in Chrome ⌥⌘I, then Application; in Safari, Develop → Show Web Inspector, then Storage.")
                step(3, "Under Cookies → claude.ai, copy the value of sessionKey.")
                step(4, "Choose Paste a Key Instead and paste it into the sessionKey field.")
            }
            .font(.callout)
            HStack {
                Button("Open claude.ai in Browser") {
                    // network: your-browser (the paste way out opens claude.ai in the browser)
                    NSWorkspace.shared.open(URL(string: "https://claude.ai")!)
                }
                Button("Paste a Key Instead", action: onPaste)
                    .keyboardShortcut(.defaultAction)
            }
            Button("Back to Sign-In Choices", action: onBack)
                .buttonStyle(.link)
                .font(.caption)
            Text("Signed up with email? Go back and choose Continue with email.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.background)
        .accessibilityElement(children: .contain)
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(n).").monospacedDigit().foregroundStyle(.secondary)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func errorPanel(_ message: String) -> some View {
        VStack(spacing: 12) {
            Text(message)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Try Again", action: onRetry)
                    .keyboardShortcut(.defaultAction)
                Button("Paste a Key Instead", action: onPaste)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct WebViewHost: NSViewRepresentable {
    let webView: WKWebView
    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
