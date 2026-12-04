# Gemdoku

Jeu de puzzle logique sur grille (inspiré de *Queens / Star Battle*) avec **génération procédurale à solution unique**, développé avec **Godot Engine 4** (GDScript) pour mobile et desktop.

> **Période de développement :** Octobre 2026  
> **Auteur :** Léandre BAUDET (Licence 3 Informatique – Le Mans Université)  
> **Téléchargement :** Voir la [Release v2.0](https://github.com/LeandreB8/gemdoku/releases/tag/v2.0) (Windows, Linux, Android APK, Web)

---

## Présentation

Dans **Gemdoku**, le joueur doit placer exactement **une gemme par ligne, par colonne et par région colorée**, avec la contrainte qu'**aucune gemme ne peut en toucher une autre** (y compris en diagonale).

### Points forts techniques & algorithmiques (`scripts/PuzzleGenerator.gd`)
- **Génération procédurale à solution unique** : solveur par **backtracking optimisé par masques binaires (bitmasks)** et élagage par suffixe (`count_solutions` / `_bt_count`) garantissant mathématiquement qu'une seule solution existe pour chaque grille.
- **Vérification de connexité par BFS** : parcours en largeur (`_is_connected_if_removed`) assurant que chaque région colorée reste connexe lors du découpage de la grille, avec 4 motifs (`standard`, `l_shapes`, `concentric`, `blocks_2x2`).
- **Progression adaptative** : grilles de **5×5 à 10×10** dont la taille est tirée selon une **loi normale (méthode de Box-Muller)** après les niveaux d'introduction.
- **Tests automatisés** : suite de tests intégrée (`tests/TestRunner.gd`).

### Fonctionnalités du jeu
- **Ergonomie mobile & desktop** : format portrait responsive, croix de déduction (`CrossDrawer.gd`), barre d'aides (`AidesToolbar.gd`), tutoriel guidé (`TutorialGuide.gd`), règles illustrées (`MiniRulesGrid.gd`, `RulesModal.gd`).
- **Sauvegarde & classement en ligne** : persistance locale (`SaveManager.gd`), synchronisation temporelle réseau (`TimeService.gd`) et leaderboard en ligne (`LeaderboardManager.gd`).

---

## Stack technique
- **Moteur :** Godot Engine 4 (GL Compatibility)
- **Langage :** GDScript
- **Architecture :** Autoload singletons (`SaveManager`, `LeaderboardManager`, `TimeService`, `AudioManager`), logique découplée (`scripts/`), scènes modulaires (`scenes/`), tests (`tests/`).

---

## Lancer le projet en local

1. Cloner le dépôt :
   ```bash
   git clone https://github.com/LeandreB8/gemdoku.git
   ```
2. *(Optionnel – pour activer le classement en ligne)* Copier `secrets.example.cfg` vers `secrets.cfg` et renseigner votre clé Dreamlo :
   ```ini
   [dreamlo]
   private_key="VOTRE_CLE_PRIVEE"
   ```
3. Ouvrir le dossier dans **Godot Engine 4** et lancer la scène principale (`scenes/Main.tscn`), ou télécharger l'exécutable dans la [Release v2.0](https://github.com/LeandreB8/gemdoku/releases/tag/v2.0).
