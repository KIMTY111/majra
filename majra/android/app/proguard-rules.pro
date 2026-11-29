# Flutter + embedding
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class dev.majra.** { *; }
-keepclasseswithmembernames class * { native <methods>; }
-dontwarn io.flutter.**
# ExoPlayer / media3 (video_player)
-keep class androidx.media3.** { *; }
-dontwarn androidx.media3.**
-keep class com.google.android.exoplayer2.** { *; }
-dontwarn com.google.android.exoplayer2.**
# CameraX (camera plugin)
-keep class androidx.camera.** { *; }
-dontwarn androidx.camera.**
# SharedPreferences / path_provider / permission_handler / image_picker
-keep class androidx.lifecycle.** { *; }
-dontwarn androidx.lifecycle.**
-keep class androidx.activity.** { *; }
-dontwarn androidx.activity.**
