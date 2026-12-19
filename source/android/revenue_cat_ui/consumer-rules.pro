####################################
# RevenueCat UI SDK
####################################
-keep class com.revenuecat.purchases.ui.** { *; }
-dontwarn com.revenuecat.purchases.ui.**

####################################
# AndroidX / AppCompat (UI SDK)
####################################
-keep class androidx.appcompat.** { *; }
-dontwarn androidx.appcompat.**

####################################
# Lifecycle / ViewModel (used by purchases-ui)
####################################
-keep class androidx.lifecycle.** { *; }
-dontwarn androidx.lifecycle.**
