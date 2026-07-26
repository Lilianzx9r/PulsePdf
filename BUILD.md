# PulsePDF — Instructions de build

## Prérequis

| Outil | Version minimale |
|-------|-----------------|
| Flutter SDK | ≥ 3.16.0 |
| Dart SDK | ≥ 3.2.0 |
| Visual Studio | 2022 — composant **"Développement Desktop en C++"** obligatoire |
| CMake | ≥ 3.14 (inclus dans VS) |
| Windows SDK | ≥ 10.0.17763.0 |
| **Mode Développeur Windows** | **Activé** — requis pour la création de liens symboliques par `flutter pub get` |

### ⚠️ Activer le Mode Développeur Windows (obligatoire)

`flutter pub get` crée des liens symboliques réels vers chaque plugin natif
dans `windows/flutter/ephemeral/.plugin_symlinks/`. Sans le Mode Développeur
actif, cette création échoue silencieusement pour certains plugins (typiquement
ceux avec une implémentation Windows volumineuse comme
`syncfusion_pdfviewer_windows`), ce qui provoque plus tard une erreur CMake
du type *"add_subdirectory given source ... which is not an existing
directory"* — sans rapport apparent avec sa vraie cause.

```powershell
start ms-settings:developers
```

Activez *"Mode développeur"*, puis **redémarrez votre terminal et votre IDE**
avant de continuer (le privilège n'est appliqué qu'aux nouveaux processus).

---

## ⚠️ Procédure de build Windows — à suivre dans l'ordre exact

```powershell
cd PulsePdf

# 1. Si un dossier build\ existe déjà d'une tentative précédente, SUPPRIMEZ-LE.
#    Un cache CMake généré avant `flutter pub get` continuera de pointer vers
#    des stubs vides même après coup — CMake ne se reconfigure pas tout seul.
Remove-Item -Recurse -Force build -ErrorAction SilentlyContinue

# 2. Récupérer les dépendances ET générer windows/flutter/ephemeral/
flutter pub get

# 3. Compiler
flutter build windows --release
# ou pour le développement avec hot reload :
flutter run -d windows
```

### Pourquoi l'ordre est important

`flutter pub get` génère `windows/flutter/ephemeral/`, qui contient :

```
ephemeral/
├── generated_config.cmake          ← FLUTTER_ROOT, PROJECT_DIR, FLUTTER_MANAGED_DIR…
├── generated_plugins.cmake         ← add_subdirectory pour chaque plugin Windows
├── generated_plugin_registrant.cc  ← enregistre file_picker, path_provider, etc.
├── flutter_windows.dll / .lib      ← moteur Flutter
├── icudtl.dat                      ← données ICU
└── cpp_client_wrapper/             ← TOUTES les sources C++ du wrapper :
    ├── flutter_engine.cc
    ├── flutter_view_controller.cc
    ├── plugin_registrar.cc
    ├── binary_messenger_impl.cc    ← requis, sinon LNK2019 sur BinaryMessengerImpl
    ├── standard_codec.cc
    ├── texture_registrar_impl.cc
    └── core_implementations.cc
```

Si vous lancez `cmake` ou ouvrez le projet dans Visual Studio **avant** `flutter pub get`,
CMake met en cache une configuration basée sur des fichiers stub vides. Relancer
`flutter pub get` après coup ne suffit pas : il faut **supprimer `build/`** pour
forcer CMake à se reconfigurer depuis zéro avec les vrais fichiers `ephemeral/`.

### Symptômes d'un cache CMake périmé

| Symptôme | Cause |
|----------|-------|
| `generated_plugin_registrant.cc not found` (warning) | `FLUTTER_MANAGED_DIR` non défini, ou `flutter pub get` n'a pas encore écrit le fichier à `windows/flutter/generated_plugin_registrant.cc` |
| `LNK2019: unresolved external symbol BinaryMessengerImpl::BinaryMessengerImpl` | `flutter_wrapper_app` a été lié sans `binary_messenger_impl.cc` (configuration stale) |
| `MSB8065 ... _phony_ has not been created` | Anodin, sans rapport avec les erreurs de link — ignorable |

**Solution dans tous les cas** : `Remove-Item -Recurse -Force build`, puis `flutter pub get`, puis rebuild.

---

## Build Android

```bash
flutter run -d android
flutter build apk --release
# → build/app/outputs/flutter-apk/app-release.apk
```

---

## Licence Syncfusion (obligatoire pour usage en production)

Les packages `syncfusion_flutter_pdfviewer` et `syncfusion_flutter_pdf`
nécessitent une clé de licence **gratuite** pour les projets avec revenus < 1 M$/an.

1. Obtenir la clé : https://www.syncfusion.com/sales/communitylicense
2. Ajouter dans `lib/main.dart` **avant** `runApp()` :

```dart
import 'package:syncfusion_flutter_core/core.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SyncfusionLicense.registerLicense('VOTRE_CLE');
  runApp(const PulsePdfApp());
}
```

---

## Architecture des fichiers CMake Windows

```
windows/
├── CMakeLists.txt          ← VERSIONNÉ — BINARY_NAME, apply_standard_settings,
│                              stubs vides pour flutter_wrapper_*, add_subdirectory
├── .gitignore               ← exclut ephemeral/ et build/ du dépôt
├── flutter/
│   ├── CMakeLists.txt      ← VERSIONNÉ — FATAL_ERROR si ephemeral/ absent ;
│   │                          sinon glob *.cc dans cpp_client_wrapper/ et les
│   │                          attache à flutter_wrapper_core / _app / _plugin
│   └── ephemeral/          ← GÉNÉRÉ par flutter pub get — non versionné
└── runner/
    ├── CMakeLists.txt      ← VERSIONNÉ — exécutable pulse_pdf, lit
    │                          generated_plugin_registrant.cc depuis
    │                          FLUTTER_MANAGED_DIR
    ├── main.cpp / flutter_window.* / win32_window.* / utils.*
    ├── Runner.rc / resource.h / runner.exe.manifest
```

### Pourquoi un glob plutôt qu'une liste figée ?

`cpp_client_wrapper/` contient un nombre de fichiers `.cc` qui varie selon
la version du Flutter SDK installée. Une liste codée en dur (juste
`flutter_engine.cc` + `flutter_view_controller.cc`) compile sans erreur de
configuration mais échoue **à l'édition de liens** (`LNK2019`) car des
symboles comme `BinaryMessengerImpl` vivent dans `binary_messenger_impl.cc`,
absent de la liste. `windows/flutter/CMakeLists.txt` utilise donc
`file(GLOB ... CONFIGURE_DEPENDS "${CPP_WRAPPER_DIR}/*.cc")` pour capturer
tous les fichiers automatiquement, quelle que soit la version du SDK.

---

## En cas d'erreur LNK2019 persistante

Si l'erreur `unresolved external symbol ... BinaryMessengerImpl` apparaît
**après** avoir déjà supprimé `build\` et relancé `flutter pub get` une fois,
le cache MSBuild/Visual Studio peut lui aussi être en cause (pas seulement
le cache CMake). Suivez la procédure complète dans
[`windows/CLEAN_REBUILD.md`](windows/CLEAN_REBUILD.md), qui nettoie également
`.dart_tool/` et force une réinstallation propre de `ephemeral/`.

## En cas d'erreur `add_subdirectory given source ... .plugin_symlinks/... which is not an existing directory`

Cette erreur indique que `flutter pub get` n'a pas correctement résolu/lié le
plugin Windows fédéré de Syncfusion (`syncfusion_pdfviewer_windows`). Le
`pubspec.yaml` de ce projet épingle désormais une version exacte connue pour
fonctionner (`25.1.35`, sans `^`) plutôt que la plage `^25.1.35`, car
Syncfusion a publié des versions ultérieures avec un bug de résolution de
plugin similaire ([issue #2414](https://github.com/syncfusion/flutter-widgets/issues/2414)).

Si vous avez déjà un `pubspec.lock` figé sur une autre version, supprimez-le
et relancez la résolution :

```powershell
Remove-Item -Force pubspec.lock
Remove-Item -Recurse -Force build, windows\flutter\ephemeral
flutter clean
flutter pub get
```

Procédure complète, y compris la purge du cache pub si l'erreur persiste
malgré la version épinglée : voir *Bug n°3* dans
[`windows/CLEAN_REBUILD.md`](windows/CLEAN_REBUILD.md).
