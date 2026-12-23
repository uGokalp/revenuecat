####################################
# RevenueCat Core SDK
####################################
-keep class com.revenuecat.purchases.** { *; }
-dontwarn com.revenuecat.purchases.**

####################################
# RevenueCat uses reflection + serialization
####################################
-keepattributes Signature
-keepattributes InnerClasses
-keepattributes EnclosingMethod
-keepattributes *Annotation*

####################################
# Kotlin / Coroutines (required)
####################################
-keep class kotlin.Metadata { *; }
-keep class kotlin.** { *; }
-dontwarn kotlin.**

-keep class kotlinx.coroutines.** { *; }
-dontwarn kotlinx.coroutines.**

####################################
# Google Billing (required by RevenueCat)
####################################
-keep class com.android.billingclient.** { *; }
-dontwarn com.android.billingclient.**

####################################
# Gson / JSON (used internally)
####################################
-keep class com.google.gson.** { *; }
-dontwarn com.google.gson.**
