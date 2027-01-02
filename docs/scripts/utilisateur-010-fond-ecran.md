# 010-fond-ecran : Fond d'écran

Mode utilisateur, script [`InstallationPCData/scripts/utilisateur/010-fond-ecran.ps1`](../../InstallationPCData/scripts/utilisateur/010-fond-ecran.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Propose des fonds d'écran, avec un aperçu de chacun :

- un ou plusieurs fonds de la société choisie au premier écran de **Configurer mon poste** ;
- les fonds communs et ceux des autres sociétés, avec le menu déroulant du haut ;
- un **diaporama** des fonds de la société montrée, ou de toutes les sociétés, avec la durée à choisir ;
- **Windows à la une**, une photo de Microsoft qui change toute seule.

Le bouton **Ouvrir les paramètres de fond d'écran** ouvre la page de Windows. **Terminer** apparaît alors, pour garder le fond choisi là-bas.

## Réglages
Dans `reglages.json`, rubrique `Societes` :

```json
"Societes": {
  "FondEcran": "holding.jpg",
  "FondsCommuns": [
    { "Nom": "Groupe", "FondEcran": "holding.jpg", "AutresFonds": ["industrie-2.jpg"] }
  ],
  "Liste": [
    { "Nom": "Societe A", "Description": "pieces voiture", "FondEcran": "voiture.jpg", "AutresFonds": ["freinage.jpg"], "Signature": "" }
  ]
}
```

| Champ | Rôle |
|---|---|
| `FondEcran`, en haut | Image des nouveaux utilisateurs ([`012-fond-ecran`](012-fond-ecran.md)), et des sociétés sans image |
| `FondsCommuns` | Facultatif : autres entrées du menu déroulant, par exemple le groupe. Elles ne sont proposées que dans cette étape, pas dans le choix de la société ni pour la signature. Champs : `Nom`, `FondEcran`, `AutresFonds` |
| `Nom`, `Description` | Texte sous l'image de la société. La description est facultative |
| `Icone` | Facultatif : nom d'une image de `icones/societes`. Sans lui, celle qui a le même nom que `FondEcran` |
| `FondEcran` d'une société | Nom de son image, proposée en premier |
| `AutresFonds` d'une société | Facultatif : liste d'autres images, entre crochets même s'il n'y en a qu'une. Sans ce champ, la société a un seul fond |
| `Signature` d'une société | Adresse de sa page de signature. Vide : page commune |

Les images sont dans `InstallationPCData/fonds-ecran`, en 1920 x 1080 ou plus. Celles du dépôt sont des dessins de test.

## À savoir
- Une image absente du dossier n'est pas proposée. Une société sans image n'est pas dans le menu déroulant.
- Les diaporamas sont ceux de Windows : aucun programme ne tourne et aucune image n'est copiée. Les images passent dans le désordre, toutes les 30 minutes par défaut. L'utilisateur peut tout changer dans les paramètres de Windows, qui peut aussi les arrêter sur batterie.
- Le diaporama garde la liste des images du jour où il est choisi : après un ajout de fonds, relancer l'étape.
- Une société avec un seul fond n'a pas de diaporama.
- Les images sont copiées sur tous les PC : les garder légères (jpg, environ 1 Mo).
- Société sans image, ou pas de société : l'image du haut est proposée. Sans image ni Windows à la une, l'étape est ignorée.
- Après un changement de société, relancer l'étape pour changer le fond d'écran.
- Un fond d'écran imposé par une GPO n'est pas remplacé : l'étape finit en avertissement.
- Rien n'est bloqué : l'utilisateur peut ensuite changer son fond d'écran, et la fenêtre le lui dit. Le programme n'y revient que si l'étape est relancée.
- Windows à la une n'est proposé que si Windows a cette fonction (fichier `C:\Windows\Resources\Themes\spotlight.theme`).
- Si une stratégie bloque Windows à la une, il n'est pas proposé et la fenêtre le dit : `DisableCloudOptimizedContent` pour le PC, `DisableWindowsSpotlightFeatures` ou `DisableSpotlightCollectionOnDesktop` pour l'utilisateur. Avant le 28/12/2026, [`020-debloat`](020-debloat.md) posait la première. Elle est retirée des PC déjà préparés par [`045-mode-utilisateur`](045-mode-utilisateur.md), que la GPO relance.
- Après le choix, l'étape attend la confirmation de Windows 5 secondes au plus. Si Windows met son image par défaut à la place, elle remet le fond d'avant et finit en avertissement.
- L'étape [`020-debloat`](020-debloat.md) coupe le contenu de Windows à la une avec les pubs. Le choisir ici le rallume pour cet utilisateur seulement ; les suggestions du menu Démarrer restent coupées.
