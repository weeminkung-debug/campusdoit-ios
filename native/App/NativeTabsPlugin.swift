import Foundation
import UIKit
import Capacitor

/// 캠퍼스두잇 iOS 셸(5번방 방식 교체 09.17): 기존 CAPBridgeViewController 진입 경로 그대로,
/// 플러그인 load()에서 브리지 VC 뷰에 UITabBar를 얹는다. 웹뷰 프레임은 건드리지 않고
/// additionalSafeAreaInsets로 하단 여백을 웹(env(safe-area-inset-bottom))에 전달한다.
@objc(NativeTabsPlugin)
public class NativeTabsPlugin: CAPPlugin, CAPBridgedPlugin, UITabBarDelegate {
    public let identifier = "NativeTabsPlugin"
    public let jsName = "NativeTabs"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "setActive", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setTabs", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setStatusBg", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "isAvailable", returnType: CAPPluginReturnPromise)
    ]
    private let tabBar = UITabBar()
    /// 하단 탭 1번(W 11-30 22:28 · 5번방 12-01 #26) 기본값. 웹이 setTabs(스펙 claude/스펙_하단탭_값_3번방.md)로 값을 주면 그 값으로 다시 그림(셸 재심사 없이 웹 배포만으로 탭 모양 변경)
    private struct Tab { var key: String; var title: String; var symbol: String; var img: UIImage?; var imgOn: UIImage?; var color: UIColor? }
    private var tabs: [Tab] = [
        Tab(key: "home",  title: "홈",      symbol: "house",           img: nil, imgOn: nil, color: nil),
        Tab(key: "find",  title: "대학 찾기", symbol: "magnifyingglass", img: nil, imgOn: nil, color: nil),
        Tab(key: "coord", title: "입시 코디", symbol: "bubble.left",     img: nil, imgOn: nil, color: nil),
        Tab(key: "cal",   title: "일정",     symbol: "calendar",        img: nil, imgOn: nil, color: nil),
        Tab(key: "my",    title: "MY",      symbol: "person",          img: nil, imgOn: nil, color: nil)
    ]
    private var selColor = UIColor(red: 0x6A/255.0, green: 0x4B/255.0, blue: 0xE6/255.0, alpha: 1)   // 1번 고른 칸 보라
    private var normColor = UIColor(red: 0x9A/255.0, green: 0xA2/255.0, blue: 0xB4/255.0, alpha: 1)
    private var bgColor: UIColor? = nil
    private var labelMode = "all"
    private static let alias: [String: String] = ["score": "find", "sched": "cal"]   // 옛 웹 키
    private static let defTitle: [String: String] = ["home": "홈", "find": "대학 찾기", "coord": "입시 코디", "cal": "일정", "my": "MY"]
    private var installed = false

    public override func load() {
        // 브리지 VC 뷰가 윈도우에 올라온 뒤에만 부착(첫 실행 스모크: 부착 시점이 빨라 탭바 미표시) — 0.3s 간격 최대 40회 재시도
        tryInstall(attempt: 0)
    }

    private func tryInstall(attempt: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + (attempt == 0 ? 0 : 0.3)) { [weak self] in
            guard let self = self, !self.installed else { return }
            // Capacitor의 CAPBridgeViewController는 view 자체가 WKWebView라 view.addSubview는 웹뷰 내부에 묻힘(스모크 실측: 탭바 비가시) → 윈도우에 직접 부착
            if let vc = self.bridge?.viewController, let win = vc.view.window, win.bounds.height > 0 {
                self.installTabBar(vc: vc, host: win)
            } else if attempt < 40 {
                self.tryInstall(attempt: attempt + 1)
            }
        }
    }

    private func installTabBar(vc: UIViewController, host: UIView) {
        installed = true
        paintStatusBg(UIColor(red: 0xE6/255.0, green: 0xDF/255.0, blue: 1, alpha: 1))   // 웹이 색을 알려 주기 전 = 화면 바탕 맨 위 색
        tabBar.delegate = self
        applyTabs(selectKey: "home")

        tabBar.overrideUserInterfaceStyle = .unspecified   // 시스템 라이트/다크 자동 추종(스모크 실측: 설치 시점 트레이트 고정 시 다크 미반영)
        // 결함① 정정: 스플래시(SplashScreen 플러그인, 1.2s) 위에 탭바가 겹침 → 웹 첫 로드 완료 + 스플래시 종료 이후 표시
        tabBar.isHidden = true
        // 프레임 기반 배치(오토레이아웃 미사용): 하단 고정 + 홈 인디케이터 영역 포함 높이
        let safeBottom = host.safeAreaInsets.bottom   // host = UIWindow
        let barH: CGFloat = 49 + safeBottom
        tabBar.frame = CGRect(x: 0, y: host.bounds.height - barH, width: host.bounds.width, height: barH)
        tabBar.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
        host.addSubview(tabBar)
        host.bringSubviewToFront(tabBar)
        tabBar.setNeedsLayout(); tabBar.layoutIfNeeded()
        pollDom(); scheduleReveal()
        // 웹 하단 여백: 탭바 본체 49pt를 세이프에어리어에 가산 → env(safe-area-inset-bottom) (5번방 09.21: 앱 라이트 전용 선언, 시스템 글라스 그대로)
        vc.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 0, bottom: 49, right: 0)
        bridge?.webView?.scrollView.verticalScrollIndicatorInsets.bottom = 49
        // 이후 삽입되는 뷰 대비 재전면
        [0.5, 1.5, 3.0, 6.0].forEach { d in
            DispatchQueue.main.asyncAfter(deadline: .now() + d) { [weak self] in
                guard let self = self, let w = self.tabBar.superview else { return }
                w.bringSubviewToFront(self.tabBar)
            }
        }
        // 스모크 런치 인자: -smokeTab <key> [-smokeAction runSim]  → +2.5s 탭 전환, +5s 상태 JSON을 Documents/smoke_<key>.json 에 기록
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-smokeTab"), i + 1 < args.count {
            let key = args[i + 1]
            let action: String? = { if let j = args.firstIndex(of: "-smokeAction"), j + 1 < args.count { return args[j + 1] } ; return nil }()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in   // 첫 진입 면책 팝업 닫기(딤 오버레이가 탭바 톤 측정에 섞이지 않게)
                self?.bridge?.webView?.evaluateJavaScript("(function(){try{var d=document.getElementById('dmAgree'); if(d) d.click();}catch(e){} return 1;})()", completionHandler: nil)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in self?.select(key) }
            if action == "openSignup" {   /* ⑪ Turnstile: 가입 화면 진입 → +6s 토큰·iframe 상태를 JSON에 기록 */
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                    self?.bridge?.webView?.evaluateJavaScript("(function(){try{var d=document.getElementById('dmAgree'); if(d) d.click();}catch(e){} try{ if(!window.__fw){ window.__fw=window.fetch; window.fetch=function(u,o){ try{ if(o&&o.headers&&o.headers['X-CampusDoIt-App']) window.__hdrSent=true; }catch(e){} return window.__fw.apply(this,arguments); }; } goSignup(); setTimeout(function(){ try{ var i=document.getElementById('suId'); i.value='smokeuser1'; checkDup('id'); }catch(e){} },800); setTimeout(function(){ try{ var t0=Date.now(); fetch(API_BASE+'/api/v1/auth/check?login_id=test111',{headers:{'X-CampusDoIt-App':(typeof APP_HDR_SECRET!=='undefined'?APP_HDR_SECRET:'')}}).then(function(r){ return r.text().then(function(b){ window.__apiCheck={status:r.status,ms:Date.now()-t0,body:b.slice(0,160),url:API_BASE+'/api/v1/auth/check'}; }); }).catch(function(e){ window.__apiCheck={status:0,err:String(e),url:API_BASE+'/api/v1/auth/check'}; }); }catch(e){ window.__apiCheck={status:-1,err:String(e)}; } },2500); }catch(e){window.__smokeErr=String(e);} return 1;})()", completionHandler: nil)
                }
            }
            if action == "runSim" {   // 로그인 게이트: 미로그인 보장(토큰 제거) → 점수 입력 후 실행 → loginView 기대. 5s·7s 2회(멱등)
                [5.0, 7.0].forEach { d in
                    DispatchQueue.main.asyncAfter(deadline: .now() + d) { [weak self] in
                        self?.bridge?.webView?.evaluateJavaScript("(function(){try{localStorage.removeItem('doit_token_v1');}catch(e){} try{var d=document.getElementById('dmAgree'); if(d) d.click();}catch(e){} try{ if(typeof _visView==='function'&&_visView()==='loginView') return 2; setScope('KR'); document.getElementById('scoreBigNum').value='88'; runSim(); }catch(e){ window.__smokeErr=String(e); } return 1;})()", completionHandler: nil)
                    }
                }
            }
            if action == "adsSmoke" {   // ⑬~⑯ 광고: ATT 상태·보상형 로드(dryRun)·네이티브 카드 로드·열쇠 0 카드 DOM → window.__ads
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                    let js = "(function(){try{var d=document.getElementById('dmAgree'); if(d) d.click();}catch(e){} window.__ads={}; try{ var P=Capacitor.Plugins.CampusAds; P.status().then(function(s){ window.__ads.status=s; }); P.showRewarded({userId:'0',dryRun:true}).then(function(r){ window.__ads.rewarded=r; }).catch(function(e){ window.__ads.rewarded={error:String(e)}; }); }catch(e){ window.__ads.err=String(e); } try{ localStorage.setItem('doit_ck_v1',JSON.stringify({v:2,uid:'',ey:2025,ans:{'Q.q1':'set','Q.q2':'n12','Q.q3':'most','Q.q4':'yes','Q.q5':'none','Q.q6':'no'},pick:{},courses:null,at:1})); COORD={profile:{fields:['공학·IT'],gpa:'2점대'},scores:[],goal:null}; ckInit(); setTimeout(function(){ try{ renderCk(); var b=document.getElementById('ckBox'); window.__ads.card={st:CK.st, cta:b.querySelectorAll('.ck-cta').length, cb:b.querySelectorAll('.ck-coach .ck-b').length, mem:!!(window.CKC&&CKC.data), txt:((b.querySelector('.ck-cta')||{}).textContent||'').trim()}; }catch(e){ window.__ads.cardErr=String(e); } },8000); }catch(e){ window.__ads.cardErr=String(e); } return 1;})()"
                    self?.bridge?.webView?.evaluateJavaScript(js, completionHandler: nil)
                }
            }
            // ⑩ 홈 레이아웃 안정: +2s·+8s 주요 요소 위치 기록 → 판정 스텝에서 이동 0 검증
            if key == "home" {
                [2.0, 8.0].forEach { d in
                    DispatchQueue.main.asyncAfter(deadline: .now() + d) { [weak self] in
                        let js = "(function(){try{var q=function(s){var e=document.querySelector(s);return e?Math.round(e.getBoundingClientRect().top+window.scrollY):null};var bn=document.getElementById('homeBn');window.__layout=window.__layout||{};window.__layout[String(\(Int(d)))]={job:q('.nh-feat'),cards:q('.nh-glb'),bnH:bn?Math.round(bn.getBoundingClientRect().height):null,slides:document.querySelectorAll('#hbnTrack .hbn-s').length,h:[].map.call(document.querySelectorAll('#homeView > *, #homeView .nvh > *'),function(e){return (e.id||String(e.className).split(' ')[0])+':'+Math.round(e.getBoundingClientRect().height)+(e.hidden?'h':'')}).join(','),err:(window.__nvErr||[]).join(' | '),web:(document.documentElement.getAttribute('data-nvinit')||'none')+'|'+(typeof nhPopFrame)+'|'+(window.__CDUMARK||'bundle')+'|'+location.href.slice(0,60)};}catch(e){}return 1;})()"
                        self?.bridge?.webView?.evaluateJavaScript(js, completionHandler: nil)
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + (action == "adsSmoke" ? 14.0 : (action == nil ? (key == "home" ? 9.0 : 6.0) : 9.0))) { [weak self] in
                let js = "JSON.stringify({view:(typeof _visView==='function'?_visView():''), nav:getComputedStyle(document.getElementById('bottomNav')).display, native:!!(document.body.classList.contains('native-tabs')), err:(window.__smokeErr||''), logged:(typeof isLoggedIn==='function'?isLoggedIn():null), layout:(window.__layout||null), api:(window.__apiCheck||null), ads:(window.__ads||null), ts:(function(){try{var f=document.querySelectorAll('#signupView iframe').length;var ex=document.querySelectorAll('#signupView [data-ts-exempt]').length;return {iframes:f,exempt:ex,origin:location.origin,hdr:(window.__hdrSent===true)}}catch(e){return {err:String(e)}}})()})"
                self?.bridge?.webView?.evaluateJavaScript(js) { res, _ in
                    guard let self = self, var str = res as? String, let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
                    str = String(str.dropLast()) + String(format: ",\"splashHideAt\":%.3f,\"revealAt\":%.3f}", self.splashHideAt, self.revealAt)
                    let fname = (action == "adsSmoke") ? "smoke_ads.json" : "smoke_\(key).json"   // 광고 캡처는 별도 파일(runSim의 score 캡처 보존)
                    try? str.write(to: dir.appendingPathComponent(fname), atomically: true, encoding: .utf8)
                }
            }
        }
    }

    // 표시 시점 = 스플래시가 걷히는 프레임과 동시(5번방 09.21): SplashScreen 플러그인의 이미지뷰(webView 서브뷰)가 제거되는 순간 + DOM 준비 → 즉시 표시. 고정 지연 없음(폴링 50ms)
    private var revealed = false
    private var splashSeen = false
    private let t0 = Date()
    private var splashHideAt: Double = -1
    private var revealAt: Double = -1
    private var domReady = false
    private func pollDom() {
        bridge?.webView?.evaluateJavaScript("document.readyState") { [weak self] res, _ in
            guard let self = self else { return }
            if let r = res as? String, r == "interactive" || r == "complete" { self.domReady = true }
            else if !self.revealed { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self.pollDom() } }
        }
    }
    private func splashVisible() -> Bool {
        guard let wv = bridge?.webView else { return false }
        return wv.subviews.contains { $0 is UIImageView && !$0.isHidden && $0.alpha > 0.05 }
    }
    private func scheduleReveal(attempt: Int = 0) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self = self, !self.revealed else { return }
            let now = Date().timeIntervalSince(self.t0)
            if self.splashVisible() { self.splashSeen = true }
            let splashGone = self.splashSeen && !self.splashVisible()
            if splashGone && self.splashHideAt < 0 { self.splashHideAt = now }
            let timeout = now > 8.0
            if (splashGone && self.domReady) || timeout {
                self.revealed = true; self.revealAt = now
                self.tabBar.isHidden = false; self.tabBar.alpha = 1
            } else { self.scheduleReveal(attempt: attempt + 1) }
        }
    }

    private static func hex(_ v: String?) -> UIColor? {
        guard var h = v?.trimmingCharacters(in: .whitespaces), h.hasPrefix("#") else { return nil }
        h.removeFirst(); guard h.count == 6, let n = UInt32(h, radix: 16) else { return nil }
        return UIColor(red: CGFloat((n >> 16) & 0xFF)/255, green: CGFloat((n >> 8) & 0xFF)/255, blue: CGFloat(n & 0xFF)/255, alpha: 1)
    }
    /// 그림 = data:image/png;base64,… (웹이 3배로 그려 넘김) 또는 https 주소(받을 때까지 기본 그림). 원본 색 그대로
    private static func image(_ v: String?, done: @escaping (UIImage?) -> Void) {
        guard let s = v, !s.isEmpty else { done(nil); return }
        if s.hasPrefix("data:"), let c = s.firstIndex(of: ",") {
            let d = Data(base64Encoded: String(s[s.index(after: c)...]), options: .ignoreUnknownCharacters)
            done(d.flatMap { UIImage(data: $0, scale: 3) }?.withRenderingMode(.alwaysOriginal)); return
        }
        guard s.hasPrefix("https://"), let u = URL(string: s) else { done(nil); return }
        URLSession.shared.dataTask(with: u) { d, _, _ in
            let im = d.flatMap { UIImage(data: $0, scale: 3) }?.withRenderingMode(.alwaysOriginal)
            DispatchQueue.main.async { done(im) }
        }.resume()
    }
    private func keyIndex(_ key: String) -> Int? {
        let k = NativeTabsPlugin.alias[key] ?? key
        return tabs.firstIndex(where: { $0.key == k })
    }
    private func applyTabs(selectKey: String?) {
        let cur = selectKey ?? (tabBar.selectedItem.map { tabs.indices.contains($0.tag) ? tabs[$0.tag].key : "home" } ?? "home")
        tabBar.items = tabs.enumerated().map { (i, t) in
            let off = t.img ?? UIImage(systemName: t.symbol)
            let on = t.imgOn ?? UIImage(systemName: t.symbol + ".fill") ?? UIImage(systemName: t.symbol)
            let item = UITabBarItem(title: labelMode == "none" ? nil : t.title, image: off, selectedImage: on)
            item.tag = i
            return item
        }
        let ap = UITabBarAppearance()
        ap.configureWithDefaultBackground()
        if let bg = bgColor { ap.backgroundColor = bg }   // iOS 26 이상은 시스템 유리라 덜 보일 수 있음
        for la in [ap.stackedLayoutAppearance, ap.inlineLayoutAppearance, ap.compactInlineLayoutAppearance] {
            la.normal.iconColor = normColor
            la.normal.titleTextAttributes = [.foregroundColor: normColor, .font: UIFont.systemFont(ofSize: 10, weight: .bold)]
            la.selected.iconColor = selColor
            la.selected.titleTextAttributes = [.foregroundColor: selColor, .font: UIFont.systemFont(ofSize: 10, weight: .bold)]
        }
        tabBar.standardAppearance = ap
        if #available(iOS 15.0, *) { tabBar.scrollEdgeAppearance = ap }
        if let i = keyIndex(cur) { tabBar.selectedItem = tabBar.items?[i] } else { tabBar.selectedItem = tabBar.items?.first }
    }

    // 웹 → 탭 값(스펙 v1). 값이 없거나 틀린 칸은 기본값
    @objc func setTabs(_ call: CAPPluginCall) {
        let arr = call.getArray("tabs", JSObject.self) ?? []
        let sel = NativeTabsPlugin.hex(call.getString("selColor")), col = NativeTabsPlugin.hex(call.getString("color")), bg = NativeTabsPlugin.hex(call.getString("bg"))
        let label = call.getString("label") ?? "all", active = call.getString("active")
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            var next: [Tab] = []
            for o in arr {
                guard let key = o["key"] as? String, !key.isEmpty else { continue }
                let base = self.tabs.first(where: { $0.key == key })
                let tt = (o["title"] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""   // 검5-15: 빈 이름이면 기본 이름
                next.append(Tab(key: key, title: tt.isEmpty ? (base?.title ?? NativeTabsPlugin.defTitle[key] ?? key) : tt, symbol: (o["ios"] as? String) ?? base?.symbol ?? "circle", img: nil, imgOn: nil, color: NativeTabsPlugin.hex(o["color"] as? String)))
            }
            if next.count >= 2 && next.count <= 5 { self.tabs = next }
            if let c = sel { self.selColor = c }; if let c = col { self.normColor = c }
            self.bgColor = bg; self.labelMode = label
            if self.installed { self.applyTabs(selectKey: active) }
            // 그림은 받는 대로 바꿔 끼움
            for o in arr {
                guard let key = o["key"] as? String else { continue }
                NativeTabsPlugin.image(o["img"] as? String) { im in
                    guard let im = im, let i = self.tabs.firstIndex(where: { $0.key == key }) else { return }
                    self.tabs[i].img = im; if self.installed { self.applyTabs(selectKey: nil) }
                }
                NativeTabsPlugin.image(o["imgOn"] as? String) { im in
                    guard let im = im, let i = self.tabs.firstIndex(where: { $0.key == key }) else { return }
                    self.tabs[i].imgOn = im; if self.installed { self.applyTabs(selectKey: nil) }
                }
            }
        }
        call.resolve()
    }

    private func select(_ key: String) {
        guard let i = keyIndex(key) else { return }
        tabBar.superview?.bringSubviewToFront(tabBar)
        tabBar.selectedItem = tabBar.items?[i]
        bridge?.webView?.evaluateJavaScript("window.__nativeTab && window.__nativeTab('\(key)')", completionHandler: nil)
    }

    // 탭 선택 → 웹 라우트
    public func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
        guard tabs.indices.contains(item.tag) else { return }
        let key = tabs[item.tag].key
        bridge?.webView?.evaluateJavaScript("window.__nativeTab && window.__nativeTab('\(key)')", completionHandler: nil)
    }

    // 웹 → 네이티브 동기
    @objc func setActive(_ call: CAPPluginCall) {
        let key = call.getString("key") ?? "home"
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let i = self.keyIndex(key) else { return }
            self.tabBar.selectedItem = self.tabBar.items?[i]
        }
        call.resolve()
    }
    @objc func isAvailable(_ call: CAPPluginCall) {
        call.resolve(["available": installed])
    }

    // 5번방 #138 ②: 상태 표시줄 자리 색 — contentInset automatic 이라 웹 내용이 상태 표시줄 아래에서 시작하고 그 위는 웹뷰 바탕(흰색)이 보였음.
    // 웹이 알려 주는 '지금 화면 맨 위 색'으로 웹뷰·스크롤 바탕·창 바탕을 칠함
    private func paintStatusBg(_ c: UIColor) {
        guard let wv = bridge?.webView else { return }
        wv.backgroundColor = c
        wv.scrollView.backgroundColor = c
        if #available(iOS 15.0, *) { wv.underPageBackgroundColor = c }
        wv.window?.backgroundColor = c
    }
    @objc func setStatusBg(_ call: CAPPluginCall) {
        guard let c = NativeTabsPlugin.hex(call.getString("color")) else { call.reject("color"); return }
        DispatchQueue.main.async { [weak self] in self?.paintStatusBg(c) }
        call.resolve()
    }
}
