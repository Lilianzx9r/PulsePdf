# Historique des correctifs CMake Windows — PulsePDF

## ⚠️ Refonte complète (dernière itération)

Après de nombreuses tentatives de correction ponctuelle, la **structure
entière** de `windows/CMakeLists.txt`, `windows/flutter/CMakeLists.txt` et
`windows/runner/CMakeLists.txt` a été **réécrite depuis zéro**, en copiant
fidèlement le code source officiel Flutter (retrouvé via l'issue
[flutter/flutter#186000](https://github.com/flutter/flutter/issues/186000)
et le template officiel `url_launcher_windows`). Cette refonte corrige
plusieurs erreurs structurelles accumulées au fil des itérations
précédentes :

### Erreur structurelle n°1 — groupes CORE et APP inversés

Toutes mes tentatives précédentes utilisaient :
- **CORE** = `flutter_engine.cc` + `flutter_view_controller.cc` ❌
- **APP** = `core_implementations.cc` + `standard_codec.cc` ❌

La vraie structure officielle est **l'inverse exact** :
- **CORE** = `core_implementations.cc` + `standard_codec.cc` ✅
  *(définit `BinaryMessengerImpl`, `TextureRegistrarImpl`, `ReplyManager`,
  `StandardMethodCodec`, `PluginRegistrar`, `PluginRegistrarManager` — tout
  ce dont un plugin tiers a besoin)*
- **APP** = `flutter_engine.cc` + `flutter_view_controller.cc` ✅
  *(uniquement nécessaire à l'exécutable runner lui-même)*

Cette inversion explique la cascade d'erreurs `LNK2019` sur
`BinaryMessengerImpl`, `ReplyManager`, `PluginRegistrar`, etc. — ces symboles
étaient bien compilés quelque part, mais pas dans la bonne bibliothèque
liée par les plugins tiers (`pdfx`, etc.).

### Erreur structurelle n°2 — cible `flutter_wrapper_core` inventée

Il n'existe **que deux** bibliothèques wrapper dans la structure officielle :

| Cible | Composition | Utilisée par |
|-------|-------------|--------------|
| `flutter_wrapper_plugin` | CORE + PLUGIN | tous les plugins tiers |
| `flutter_wrapper_app`    | CORE + APP    | l'exécutable `pulse_pdf.exe` |

Une troisième cible `flutter_wrapper_core` avait été inventée dans mes
versions précédentes — elle n'existe pas dans la structure officielle et
compliquait inutilement la configuration.

### Erreur structurelle n°3 — mauvais dossier d'installation

`CMAKE_INSTALL_PREFIX` doit être `$<TARGET_FILE_DIR:pulse_pdf>` —
**exactement le dossier où atterrit l'exécutable** (`runner\Debug\` ou
`runner\Release\`) — et non un dossier séparé `build\windows\x64\bundle\`
comme dans mes versions précédentes. Cette correction rend **inutiles** les
copies `POST_BUILD` manuelles de DLL que j'avais ajoutées précédemment
(retirées dans cette version) : le mécanisme `install()` standard, avec le
bon préfixe, place désormais correctement DLL/données à côté de l'exe.

### Erreur structurelle n°4 — `/WX` retiré puis réintégré

Une itération précédente avait retiré `/WX` (warnings-as-errors) en pensant
que c'était la cause d'un échec de compilation `url_launcher_windows`. En
réalité, l'erreur en question (`C2664`) était un vrai **type mismatch**, pas
un warning — `/WX` n'y était pour rien. Le vrai correctif pour ce problème
a été de remplacer `pdfrx` par `pdfx` (voir historique des dépendances dans
`pubspec.yaml`). `/WX` est donc réintégré, conforme à la configuration
officielle `flutter create`.

---

## Procédure de reconstruction complète

```powershell
cd PulsePdf

# Fermer Visual Studio s'il a le projet ouvert
Remove-Item -Recurse -Force build                                  -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force windows\flutter\ephemeral              -ErrorAction SilentlyContinue
Remove-Item -Force windows\flutter\generated_plugin_registrant.cc  -ErrorAction SilentlyContinue
Remove-Item -Force windows\flutter\generated_plugin_registrant.h   -ErrorAction SilentlyContinue
Remove-Item -Force windows\flutter\generated_plugins.cmake         -ErrorAction SilentlyContinue
Remove-Item -Force pubspec.lock                                    -ErrorAction SilentlyContinue

flutter clean
flutter pub get
flutter run -d windows
```

## Composition finale des wrapper targets (définitive)

| Target | Sources | Utilisé par |
|--------|---------|-------------|
| `flutter_wrapper_plugin` | `core_implementations.cc`, `standard_codec.cc`, `plugin_registrar.cc` | tous les plugins tiers (pdfx, file_picker, path_provider, shared_preferences…) |
| `flutter_wrapper_app`    | `core_implementations.cc`, `standard_codec.cc`, `flutter_engine.cc`, `flutter_view_controller.cc` | l'exécutable `pulse_pdf.exe` |

## Diagnostic rapide des symptômes historiques

| Symptôme | Cause | Statut |
|----------|-------|--------|
| `Cannot open include file: flutter/method_channel.h` | Mauvais chemin d'include sur la cible `flutter` | Résolu par la refonte complète |
| `LNK2019 BinaryMessengerImpl / ReplyManager / PluginRegistrar` | Groupes CORE/APP inversés | **Cause racine identifiée et corrigée** |
| `/generated_plugin_registrant.cc` (chemin vide) | `FLUTTER_MANAGED_DIR` non défini | Résolu |
| `add_subdirectory .plugin_symlinks/xxx not existing` | `generated_plugins.cmake` inclus au mauvais endroit | Résolu (inclus depuis la racine, après `add_subdirectory("runner")`) |
| DLL manquantes au lancement (`flutter run`) | Mauvais `CMAKE_INSTALL_PREFIX` | Résolu par le bon préfixe (plus besoin de hacks POST_BUILD) |
| `MSB3073 INSTALL.vcxproj` | Conséquence des erreurs ci-dessus | Devrait disparaître avec cette refonte |
| `CMake Deprecation Warning` (VERSION 3.14) | Syntaxe `<min>` seule dépréciée | Résolu (`3.14...3.25`) |
