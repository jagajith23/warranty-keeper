# The notifications plugin saves what it has scheduled by field name and reads it back
# after a restart or an app update, so its classes must keep their names.
-keep class com.dexterous.flutterlocalnotifications.** { *; }
