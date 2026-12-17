# flutter_local_notifications persists scheduled notifications as JSON with
# Gson and reads them back in ScheduledNotificationBootReceiver (after a
# reboot or an app update) and ScheduledNotificationReceiver (when a
# reminder fires). That read uses anonymous Gson TypeToken subclasses,
# which rely on the generic Signature attribute. Flutter enables R8
# shrinking for release builds, and without these rules R8 strips the
# signatures, so the receivers crash with
# "RuntimeException: Missing type parameter." in release builds only.
# Rules follow the Gson Android example referenced by the plugin docs.

# Gson uses generic type information stored in a class file when working
# with fields. Keep all of it.
-keepattributes Signature

# For using GSON @Expose annotation
-keepattributes *Annotation*

# Gson specific classes
-dontwarn sun.misc.**
#-keep class com.google.gson.stream.** { *; }

# Prevent R8 from stripping interface information from TypeAdapter,
# TypeAdapterFactory, JsonSerializer, JsonDeserializer instances (so they
# can be used in @JsonAdapter)
-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer

# Prevent R8 from leaving Data object members always null
-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}

# Retain generic signatures of TypeToken and its subclasses with R8
# version 3.0 and higher. This is the rule whose absence caused the
# boot-receiver crash.
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken

# Keep the notification plugin's own classes and model fields intact:
# scheduled-notification JSON written by one release is read back by the
# next (MY_PACKAGE_REPLACED), so field and enum names must stay stable
# across updates.
-keep class com.dexterous.** { *; }
