# PulsePDF 📄

Application Flutter multiplateforme (Android & Windows) pour visualiser, éditer et signer des fichiers PDF.

## Fonctionnalités

| Fonction | Description |
|----------|-------------|
| 📄 Visualisation | Rendu PDF haute qualité, zoom, pagination |
| ✏️ Annotations texte | Ajout de texte avec couleur et taille de police configurables |
| 🟡 Surlignage | Surligneur jaune (couleur paramétrable) |
| 🖊️ Signature manuscrite | Canvas de dessin avec épaisseur et couleur de stylo |
| 🔖 Tampons (Stamps) | 6 tampons prédéfinis + tampon personnalisé |
| 💾 Sauvegarde | Export PDF annoté avec choix du chemin (Windows) ou dossier Documents (Android) |
| 🕒 Fichiers récents | Historique des 20 derniers fichiers ouverts |

## Prérequis

- Flutter SDK ≥ 3.16.0
- Dart SDK ≥ 3.2.0
- Android SDK 21+ / Windows 10+

## Installation

```bash
# Cloner ou décompresser le projet
cd PulsePdf

# Installer les dépendances
flutter pub get

# Lancer sur Android (émulateur ou appareil connecté)
flutter run -d android

# Lancer sur Windows
flutter run -d windows

# Builder APK
flutter build apk --release

# Builder Windows
flutter build windows --release
```

## Architecture

```
lib/
├── main.dart                   # Point d'entrée, thème Material 3
├── models/
│   └── pdf_document_model.dart # Modèles : PdfAnnotation, PdfDocumentModel
├── screens/
│   ├── home_screen.dart        # Écran d'accueil + fichiers récents
│   ├── viewer_screen.dart      # Visionneuse + couche d'édition
│   └── signature_screen.dart   # Écran de signature manuscrite
├── services/
│   ├── pdf_service.dart        # Chargement, sauvegarde, rendu annotations → PDF
│   └── recent_files_service.dart # Persistance historique (SharedPreferences)
└── widgets/
    ├── annotation_layer.dart   # Overlay drag-and-drop des annotations
    ├── toolbar.dart            # Barre d'outils latérale
    ├── stamp_picker.dart       # Sélecteur de tampons (bottom sheet)
    └── text_annotation_dialog.dart # Dialog de saisie de texte
```

## Tampons disponibles

- ✅ **APPROUVÉ** (vert)
- ❌ **REFUSÉ** (rouge)
- 🔒 **CONFIDENTIEL** (rouge foncé)
- 📝 **BROUILLON** (gris)
- ⚡ **URGENT** (orange)
- 🔍 **À RÉVISER** (bleu)
- ✏️ **Personnalisé** (votre texte)

## Dépendances principales

| Package | Usage |
|---------|-------|
| `syncfusion_flutter_pdfviewer` | Rendu PDF |
| `syncfusion_flutter_pdf` | Génération/édition PDF |
| `signature` | Canvas de signature |
| `file_picker` | Sélecteur de fichiers natif |
| `flutter_colorpicker` | Sélecteur de couleur |
| `google_fonts` | Typographie (Inter) |
| `flutter_animate` | Animations fluides |

## Notes

- La licence **Syncfusion Community** est gratuite pour les revenus < $1M/an.
  Obtenez votre clé gratuite sur https://www.syncfusion.com/sales/communitylicense
- Les annotations sont rendues **dans le PDF final** grâce à `syncfusion_flutter_pdf`.
- Les coordonnées des annotations sont stockées en valeurs relatives (0–1) pour être indépendantes de la taille d'affichage.

## Gestionnaire de pages (nouveau)

Accessible via le bouton **⊞ Gérer** dans la barre latérale ou l'icône 🗂 dans la barre d'outils.

| Action | Description |
|--------|-------------|
| 👁 Aperçu | Appuyez sur une page pour voir un aperçu plein écran |
| 🗑 Supprimer | Marque la page comme supprimée (restaurable) |
| ↕ Réordonner | Maintenez et glissez pour changer l'ordre des pages |
| ➕ Importer | Importez un PDF externe, choisissez les pages et la position d'insertion |
| ✅ Appliquer | Génère le nouveau PDF avec les modifications et recharge la visionneuse |

Les pages supprimées sont marquées visuellement (grisées, badge "SUPPRIMÉE") et peuvent être restaurées avant confirmation.
Les pages importées depuis d'autres PDF sont clairement identifiées par leur source.
