# Keep flutter_local_notifications & Gson/scheduled alarm classes intact under R8
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer
-keepattributes Signature
-keepattributes *Annotation*
-keepattributes EnclosingMethod
-keepattributes InnerClasses

# Keep WorkManager & receivers
-keep class androidx.work.** { *; }
-keep class com.smarttimetable.smart_timetable_app.TimeChangeReceiver { *; }
-keep class com.smarttimetable.smart_timetable_app.MainActivity { *; }

# Suppress harmless missing-class notes from optional desktop/Google deps
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
-dontwarn org.slf4j.**
