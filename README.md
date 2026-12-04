# LootRollWindow

Regroupe les rolls de butin d'un donjon ou d'un raid dans une seule fenêtre déplaçable, à la place des cadres séparés de l'interface d'origine.

![Fenêtre de rolls](screenshot.jpg)

Quand plusieurs objets partent en roll, chacun a son Need, sa Cupidité, son Désenchantement et son Pass. La ligne **All** en haut reprend ces quatre choix et les applique à tous les objets encore affichés. Pass sur tout ferme la fenêtre.

La fenêtre montre quatre objets, puis une barre de défilement. En dessous de quatre, elle se resserre sur le nombre d'objets. L'infobulle reste disponible sur l'icône et sur le nom. Un bouton inutilisable, par exemple un Need interdit, est grisé et le survol indique pourquoi. La position de la fenêtre est mémorisée.

L'addon est écrit pour World of Warcraft 3.3.5 (Interface 30300).

## Commandes

- `/lrw test` affiche un aperçu sans être en groupe. Un second `/lrw test` le ferme. Les clics de l'aperçu ne lancent aucun roll.
- `/lrw reset` remet la fenêtre à gauche de l'écran.
- `/lootroll` est un alias de `/lrw`.

## Installation

Copier le dossier `LootRollWindow` dans `Interface/AddOns`, puis taper `/reload` en jeu.
