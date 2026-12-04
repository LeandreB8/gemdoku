# Gemdoku

Jeu de puzzle logique développé avec **Godot Engine 4** (GDScript), conçu pour mobile (format portrait) et desktop.

> **Période de développement :** Octobre 2026  
> **Auteur :** Léandre BAUDET (Licence 3 Informatique – Le Mans Université)

---

## Présentation

**Gemdoku** est un jeu de réflexion sur grille mêlant déduction logique et placement stratégique de gemmes. Chaque grille est générée de manière procédurale avec une solution valide, accompagnée d'un système d'aides, de sauvegarde locale et d'un classement en ligne.

### Fonctionnalités principales
- **Génération procédurale de puzzles** (`scripts/PuzzleGenerator.gd`) et validation de grille en temps réel (`scripts/Board.gd`, `scripts/Cell.gd`).
- **Interface complète et ergonomique** : HUD, barre d'outils d'aides (`AidesToolbar.gd`), tutoriel interactif (`TutorialGuide.gd`), fenêtres de règles, paramètres et profil joueur.
- **Sauvegarde & classement en ligne** : persistance locale (`autoload/SaveManager.gd`), synchronisation temporelle (`autoload/TimeService.gd`) et leaderboard en ligne (`autoload/LeaderboardManager.gd`).
- **Tests automatisés** : suite de tests intégrée dans `tests/TestRunner.gd`.

---

## Stack technique
- **Moteur :** Godot Engine 4 (GL Compatibility)
- **Langage :** GDScript
- **Architecture :** Autoload singletons (`SaveManager`, `LeaderboardManager`, `TimeService`, `AudioManager`), scènes modulaires (`scenes/`), scripts découplés (`scripts/`), tests (`tests/`).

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
3. Ouvrir le dossier dans **Godot Engine 4** et lancer la scène principale (`scenes/Main.tscn`).
