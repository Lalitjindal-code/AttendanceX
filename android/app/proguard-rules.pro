# Flutter wrapper
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.**  { *; }
-keep class io.flutter.plugins.**  { *; }

# Google Mobile Ads (AdMob)
-keep class com.google.android.gms.ads.** { *; }
-keep class com.google.ads.** { *; }
-keep class com.google.android.gms.ads.identifier.** { *; }

# Firebase (if needed)
-keep class com.google.firebase.** { *; }

# General safety rules for Android
-keepattributes Signature
-keepattributes *Annotation*
-keep class sun.misc.Unsafe { *; }
-dontwarn com.google.android.gms.**
-dontwarn com.google.android.play.core.**

# ML Kit Text Recognition (Prevent R8 crash for missing language models)
-dontwarn com.google.mlkit.vision.text.**

# Home widget (Glance/HomeWidget reflection safety)
-keep class com.lalitjindal.attendify.widget.** { *; }

# WorkManager + Room (reflection-created database impl)
-keep class androidx.work.** { *; }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class * extends androidx.room.RoomDatabase { *; }
-keep class androidx.startup.** { *; }

# flutter_local_notifications + Gson (pendingNotificationRequests / alarm restore)
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keepattributes EnclosingMethod,InnerClasses
