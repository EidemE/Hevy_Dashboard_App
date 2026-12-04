# flutter_local_notifications sérialise les notifications programmées avec Gson.
# Sans ces règles, R8 supprime les signatures génériques en release
# ("Missing type parameter" lors de la (re)programmation / annulation).
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keep class com.dexterous.** { *; }
