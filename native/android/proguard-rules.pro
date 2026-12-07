# 캠퍼스두잇 안드로이드 셸 — R8(코드 줄이기·난독화) 지킬 규칙 (5번방 #165, 1.0.4)
# 오류 기록을 풀 수 있게 줄 번호는 남김(mapping.txt는 .aab에 같이 실림)
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# 1) 앱 안 플러그인(하단 탭·광고·자동 업데이트): Capacitor가 이름과 주석(@CapacitorPlugin·@PluginMethod)으로 찾아 부름 → 이름을 바꾸면 웹이 못 부름
-keep class com.campusdoit.app.** { *; }
-keep @com.getcapacitor.annotation.CapacitorPlugin class * { *; }
-keepclassmembers class * { @com.getcapacitor.PluginMethod public <methods>; }

# 2) Capacitor 본체·공식 플러그인(앱·브라우저·시작 화면·로컬 알림): 플러그인 등록·웹 다리가 리플렉션을 씀
-keep class com.getcapacitor.** { *; }
-keep class com.capacitorjs.plugins.** { *; }
-dontwarn org.apache.cordova.**

# 3) 웹뷰 ↔ 기기 다리
-keepclassmembers class * { @android.webkit.JavascriptInterface <methods>; }

# 4) 광고(Google Mobile Ads)·Material 은 라이브러리에 든 규칙을 그대로 씀 — 여기서 더하지 않음
