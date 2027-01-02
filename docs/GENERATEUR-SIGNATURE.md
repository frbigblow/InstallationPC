# Générateur de signature

Page web qui fabrique les signatures mail des sociétés. Un seul fichier HTML, sans serveur ni installation. [Retour à la documentation](DOCUMENTATION.md)

## Fichiers

Dans `InstallationPCData\signature` :

| Fichier | Rôle |
|---|---|
| `generateur-signature.html` | La vraie page, avec les logos. Jamais sur un dépôt public |
| `generateur-signature-config.js` | Ses réglages, à garder **à côté d'elle** |
| `generateur-signature-exemple.html` | Page d'exemple : sociétés, logos et adresses inventés |
| `generateur-signature-exemple-config.js` | Les réglages de la page d'exemple |

L'étape [`070-signature`](scripts/utilisateur-070-signature.md) ouvre la vraie page si elle est là, sinon la page d'exemple. La page marche aussi seule, par un double-clic ou sur un serveur web simple : il faut alors copier les deux fichiers ensemble.

## Utiliser la page

1. Choisir la société et remplir les champs. Un téléphone vide retire sa ligne.
2. Cliquer sur **Copier** au-dessus du modèle voulu, puis suivre le tuto de son Outlook, dans l'un des deux menus déroulants en haut de la page : **Outlook web ou application du Microsoft Store**, avec un bouton qui ouvre la bonne page d'Outlook, ou **Outlook classique**.
3. Pour ne pas la créer à la main dans Outlook classique, cocher **J'utilise Outlook classique** : le bouton **Ajouter à Outlook classique** apparaît. Il ne marche que si la page est ouverte par l'étape ; sinon il est grisé, et il reste le tuto. Les boutons restent aussi grisés tant que le prénom, le nom, le poste et le mail ne sont pas remplis ; la raison s'affiche au survol.

| Option | Où | Effet |
|---|---|---|
| **Voir en mode sombre** | En haut à droite | Aperçu approché dans un Outlook sombre. La signature ne change pas |
| **Mode sobre** | Menu **Société, adresse et formule** | Trois cases, **Nom**, **Intitulés** et **Séparateurs** : cochée, la partie passe en noir ou en gris ; décochée, elle prend la couleur de la société. Les logos et les drapeaux restent en couleur |
| **Intitulés** | Menu replié | Change « Tel », « Port », « Mail » et le lien |

## Régler la page

Ouvrir `generateur-signature-config.js` avec un clic droit puis **Modifier**, ou avec le Bloc-notes. **Pas de double-clic** : Windows essaierait de l'exécuter. Enregistrer, puis recharger la page avec F5.

Il s'écrit comme du JSON, avec des commentaires en plus (`//`). Un vrai fichier `.json` ne marcherait pas quand la page est ouverte par un double-clic, car le navigateur refuse de le lire.

```js
const CONFIG = {
  "modeSobre": { "nom": true, "intitules": true, "separateurs": true },
  "formule": "Cordialement,",
  "lien": "Groupe Exemple",
  "site": "https://exemple.fr/",
  "societes": {
    "groupe":    { "nom": "Groupe Exemple", "modeles": [1],    "rue": "1 rue de l'Exemple", "ville": "00000 Ville (FRANCE)" },
    "societe-a": { "nom": "Société A",      "modeles": [2, 4], "rue": "2 rue de l'Exemple", "ville": "00000 Ville (FRANCE)" }
  }
};
```

| Réglage | Effet |
|---|---|
| `modeSobre` | Une valeur par case, `nom`, `intitules` et `separateurs`. `true` : cochée à l'ouverture, donc sans couleur. `false` : décochée. L'utilisateur peut les changer. `"modeSobre": true` ou `false` seul vaut pour les trois. Le lien suit le nom |
| `formule`, `lien`, `site` | Textes proposés à l'ouverture |
| `modeles` | Modèles permis : `[1]` un seul, `[2, 4]` deux, `[1, 2, 3, 4]` tous. `[]` retire la société de la liste |
| `nom`, `rue`, `ville` | Nom et adresse proposés. L'adresse de la fiche AD passe devant si elle est remplie |

| Modèle | Société | Groupe |
|---|---|---|
| 1 | Logo à gauche | Logo à gauche |
| 2 | Logo en haut | Logo en haut |
| 3 | Logo en haut, en colonne | Logo en haut, en colonne |
| 4 | Compact | Frise de logos |

- Le nom au début de chaque ligne (`"societe-a"`) relie la ligne à la page : ne pas le changer.
- Une société absente du fichier garde les valeurs de la page et tous les modèles.
- Fichier absent ou mal écrit : la page le dit en rouge et propose tous les modèles.
- Ajouter une société ou changer un logo demande de refaire la page : les images sont dedans.
