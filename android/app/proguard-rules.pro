# sing-box / gomobile
-keep class go.** { *; }
-keep class libcore.** { *; }
-keepattributes *Annotation*
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
