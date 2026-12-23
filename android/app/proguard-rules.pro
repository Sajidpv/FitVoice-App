# R8 keep rules for the release build. Flutter adds its own rules; these cover
# plugins that reach classes by reflection or from native code.
# A shrunk build can break only at run time: before a store upload, try voice
# commands, a purchase, a scheduled reminder and a tracked walk on a phone.

# Generic reflection support
-keepattributes Signature
-keepattributes *Annotation*
-keepattributes InnerClasses,EnclosingMethod

# Firebase / Play services (firebase_core, firebase_auth, cloud_firestore,
# firebase_messaging; play-services-fitness and -location used by ActivityTracker.kt)
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**

# flutter_local_notifications: scheduled reminders are saved with Gson and read
# back after a restart.
-keep class com.dexterous.** { *; }
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keepclassmembers,allowobfuscation class * {
    @com.google.gson.annotations.SerializedName <fields>;
}

# workmanager
-keep class androidx.work.** { *; }
-keep class dev.fluttercommunity.workmanager.** { *; }

# purchases_flutter (RevenueCat)
-keep class com.revenuecat.purchases.** { *; }
-dontwarn com.revenuecat.purchases.**

# Flutter's deferred components refer to Play Core, which this app doesn't ship.
-dontwarn com.google.android.play.core.**
