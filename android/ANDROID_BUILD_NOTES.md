# Notes de build Android — PulsePDF

## Bug n°1 — `app_plugin_loader.gradle` appliqué de façon impérative

### Symptôme

```
FAILURE: Build failed with an exception.
* Where:
Script 'D:\flutter\packages\flutter_tools\gradle\app_plugin_loader.gradle' line: 9
* What went wrong:
A problem occurred evaluating script.
> You are applying Flutter's app_plugin_loader Gradle plugin imperatively
  using the apply script method, which is not possible anymore.
```

### Cause

Les anciens templates de projet Flutter généraient un `android/settings.gradle`
utilisant la syntaxe **impérative** :

```groovy
include ':app'
def flutterSdkPath = ...
apply from: "$flutterSdkPath/packages/flutter_tools/gradle/app_plugin_loader.gradle"
```

Les versions récentes du Flutter Gradle Plugin **rejettent** cette méthode
`apply from:` — elle doit être remplacée par un bloc `plugins {}` **déclaratif**.

### Correctif

`android/settings.gradle` utilise un bloc `pluginManagement { includeBuild(...) }`
+ `plugins { id "dev.flutter.flutter-plugin-loader" ... }` déclaratif au lieu
de `apply from:`.

---

## Bug n°2 — incohérence d'ID de plugin Kotlin

### Symptôme

```
* Where:
Build file 'C:\PulsePdf\android\app\build.gradle' line: 6
```
(échec silencieux à l'application du bloc `plugins {}`)

### Cause

`android/settings.gradle` déclarait le plugin Kotlin sous l'ID complet
**`org.jetbrains.kotlin.android`** (avec sa version), mais
`android/app/build.gradle` l'appliquait sous l'ancien alias
**`kotlin-android`** — un ID différent pour Gradle, jamais pré-déclaré avec
une version nulle part, donc impossible à résoudre.

### Correctif

`android/app/build.gradle` utilise désormais le même ID exact que
`settings.gradle` : `id "org.jetbrains.kotlin.android"`.

---

## Bug n°3 — version Gradle trop ancienne pour le plugin Flutter

### Symptôme

```
* What went wrong:
An exception occurred applying plugin request [id: 'dev.flutter.flutter-gradle-plugin']
> Failed to apply plugin 'dev.flutter.flutter-gradle-plugin'.
   > Error: Your project's Gradle version (8.4.0) is lower than Flutter's
     minimum supported version of 8.7.0. Please upgrade your Gradle version.
```

### Cause

Le SDK Flutter installé exige Gradle ≥ 8.7.0, mais le wrapper du projet
pointait vers Gradle 8.4 — insuffisant pour les versions récentes de Flutter.

### Correctif

- `android/gradle/wrapper/gradle-wrapper.properties` : Gradle **8.4 → 8.11.1**
- `android/settings.gradle` : Android Gradle Plugin (AGP) **8.1.0 → 8.9.1**

Ces deux versions sont testées ensemble (AGP 8.9.1 est compatible avec
Gradle 8.11.1 selon la matrice officielle Android). Kotlin reste à 1.9.10,
compatible avec cette paire.

---

## État final des versions

| Composant | Version |
|-----------|---------|
| Gradle (wrapper) | 8.11.1 |
| Android Gradle Plugin (AGP) | 8.9.1 |
| Kotlin | 1.9.10 |
| compileSdk / targetSdk | géré dynamiquement via `flutter.compileSdkVersion` / `flutter.targetSdkVersion` |
| minSdk | 21 |

## Procédure de build Android

```bash
cd PulsePdf
flutter clean
flutter pub get
flutter build apk --release
# → build/app/outputs/flutter-apk/app-release.apk

# ou pour développement avec hot reload :
flutter run -d android
```

## Si une nouvelle incompatibilité de version apparaît

Matrice de compatibilité officielle Gradle ↔ AGP :
https://developer.android.com/studio/releases/gradle-plugin#updating-gradle

En général : le message d'erreur de Gradle/Flutter indique explicitement la
version minimale requise — monter Gradle en premier, puis aligner AGP sur
une version testée avec cette version de Gradle si une nouvelle erreur de
compatibilité apparaît ensuite (rare si les deux versions ci-dessus sont
utilisées ensemble).
