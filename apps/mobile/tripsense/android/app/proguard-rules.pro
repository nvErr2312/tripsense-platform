# Flutter and plugins ship their own consumer rules; keep the few reflective
# entry points used by MapLibre and Dio's Cronet-free stack.
-keep class org.maplibre.** { *; }
-dontwarn org.maplibre.**
-dontwarn javax.annotation.**
