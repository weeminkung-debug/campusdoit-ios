/* 캠퍼스두잇 sw.js — 네트워크 우선 · 즉시 교체
   버전은 아래 VERSION 상수가 유일한 기준(주석에 버전 기재 금지 — 불일치 방지).
   배포 때마다 VERSION을 UI 빌드번호에 맞춰 올리면 됨. */
const VERSION = "b597d";
const CACHE = "doit-" + VERSION;

/* 설치 즉시 대기 없이 활성화 */
const PRECACHE = ["appdata.json", "offline.html", "cat_conv.png","cat_min.png","cat_dict.png","cat_hub.png","cat_tuition.png","cat_fee.png","cat_past.png?v=2"];   /* [b592g] 카테고리 아이콘 프리캐시(즉시 표시) */   /* 애플심사 09.11: 오프라인 폴백 셸 */   /* W 09.03: 평면 배포 */   /* [b581 ⓐ] 분할 데이터 프리캐시 (오프라인·TWA 첫 로드) */
self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => { c.add("pretendard_kr.woff2?v=1").catch(() => {}); c.add("nv/st_doit.webp").catch(() => {});   /* 8번방: 인터넷 끊김 화면 두잇이 — 끊긴 뒤에도 보이게 */   /* 글씨는 따로: 못 받아도 나머지 미리 담기는 그대로(검수5 #150) */ return c.addAll(PRECACHE); }).catch(() => {}));
  self.skipWaiting();
});

/* 활성화 시: 옛 캐시 전부 삭제 + 열려있는 탭 즉시 인수 */
self.addEventListener("activate", (e) => {
  e.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

/* 네트워크 우선: 항상 서버 최신을 먼저, 실패(오프라인) 시에만 캐시 */
self.addEventListener("fetch", (e) => {
  const req = e.request;
  if (req.method !== "GET") return;                          // API POST 등은 손대지 않음
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;           // turnstile 등 외부는 통과
  if (url.pathname.startsWith("/api/")) return;              // [F5-10] API 응답(관리자·개인 데이터)은 캐시 적재·폴백 모두 제외

  /* [b592g] 정적 자산(이미지·폰트)은 캐시 우선(즉시 표시) + 백그라운드 갱신 — 내비 아이콘 지연 해소 */
  if (/\.(png|jpe?g|webp|gif|svg|ico|woff2?|ttf|otf)$/i.test(url.pathname)) {
    e.respondWith(
      caches.match(req).then((hit) => {
        const net = fetch(req).then((res) => {
          if (res && res.ok) { const c = res.clone(); caches.open(CACHE).then((cc) => cc.put(req, c)).catch(() => {}); }
          return res;
        }).catch(() => hit || Response.error());
        return hit || net;
      })
    );
    return;
  }

  e.respondWith(
    fetch(req)
      .then((res) => {
        if (res && res.ok) {
          const copy = res.clone();
          caches.open(CACHE).then((c) => c.put(req, copy)).catch(() => {});
        }
        return res;
      })
      .catch(() => {
        /* 애플심사 09.11 · W 09.16: 문서(내비게이션) 요청 실패 시 구버전 캐시 HTML 대신 항상 오프라인 폴백 셸 */
        if (req.mode === "navigate" || (req.headers.get("accept") || "").includes("text/html")) {
          return caches.match("offline.html").then((o) => o || Response.error());
        }
        return caches.match(req).then((hit) => hit || Response.error());
      })
  );
});
