# Keep ML Kit OCR & Image Labeling classes intact in R8 release builds
-keep class com.google.mlkit.** { *; }
-keep class com.google_mlkit_commons.** { *; }
-keep class com.google_mlkit_text_recognition.** { *; }
-keep class com.google_mlkit_image_labeling.** { *; }
-keep class com.google.android.gms.vision.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-keep class com.google.android.odml.** { *; }

# Keep photo_manager & workmanager plugin classes
-keep class com.fluttercandies.photo_manager.** { *; }
-keep class dev.fluttercommunity.workmanager.** { *; }

# Optional ML Kit non-Latin script models not bundled in Latin-only builds
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
