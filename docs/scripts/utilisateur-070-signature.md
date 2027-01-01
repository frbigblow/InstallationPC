# 070-signature : Signature mail

Mode utilisateur, script [`InstallationPCData/scripts/utilisateur/070-signature.ps1`](../../InstallationPCData/scripts/utilisateur/070-signature.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Ouvre le générateur de signature dans le navigateur. L'utilisateur remplit ses informations, choisit un format, puis l'ajoute à Outlook.

## Ce que fait l'utilisateur

| Outlook | Bouton de la page | Suite |
|---|---|---|
| Outlook classique | **Ajouter à Outlook classique** | L'étape crée la signature et, si la case est cochée, la met par défaut |
| Outlook web ou du Microsoft Store | **Copier** | À coller dans les paramètres de signature d'Outlook : ses signatures sont en ligne, pas sur le PC |

- La société choisie au premier écran est déjà sélectionnée dans la page.
- Sur un PC du domaine, la page est préremplie avec la fiche de l'utilisateur dans l'AD : prénom (`givenName`), nom (`sn`), poste (`title`), mail (`mail`), téléphone (`telephoneNumber`) et portable (`mobile`). L'adresse (`streetAddress`, `postalCode`, `l`, `co`) remplace celle de la société si la rue et la ville sont remplies dans l'AD, sinon celle de la société reste. Tout reste modifiable, et rien n'est écrit dans l'AD. Avec un compte du PC, ou si le domaine ne répond pas en 10 secondes, les champs restent vides.
- Les menus repliés **Société, adresse et formule** et **Intitulés** changent les textes de la signature. Le bouton **Voir en mode sombre** montre un aperçu approché dans un Outlook sombre.
- La case **J'utilise Outlook classique** affiche le bouton **Ajouter à Outlook classique**. Elle est cochée d'avance si l'utilisateur a choisi Outlook classique dans [`050-outlook`](utilisateur-050-outlook.md) et qu'il est installé ; sinon, il peut la cocher lui-même. Le bouton ne marche que si la page est ouverte par l'étape.
- Deux menus déroulants en haut de la page montrent comment créer la signature à la main : un pour Outlook web et l'application du Store, avec le bouton **Ouvrir la signature Outlook web**, un pour Outlook classique.
- La petite fenêtre **Ma signature** doit rester ouverte pendant ce temps. En mode automatique, elle se ferme seule après un ajout ou une copie.
- L'étape ouvre aussi l'Outlook choisi dans [`050-outlook`](utilisateur-050-outlook.md) : au début pour coller, à la fin pour Outlook classique. Sans mail, elle est ignorée.
- Sans signature ajoutée ni copiée, elle finit en avertissement et peut être relancée.

## Poser la page

L'étape prend la première trouvée :

1. l'adresse `Signature` de la société, sinon l'adresse commune, si c'est bien le générateur :

   ```json
   "Signature": { "Url": "https://exemple.fr/generateur-signature.html" }
   ```

2. le fichier `InstallationPCData\signature\generateur-signature.html` du programme, à poser sur le PC ou à côté de `InstallationPC.ps1` sur la clé USB ;
3. la page d'exemple du dépôt, `InstallationPCData\signature\generateur-signature-exemple.html` : sociétés, logos et adresses inventés ;
4. sinon, l'adresse s'ouvre simplement dans le navigateur. Sans adresse, l'étape est ignorée.

La vraie page contient les logos et les adresses des sociétés : **jamais sur ce dépôt public**, le `.gitignore` l'écarte. Un serveur web simple suffit pour la version en ligne, sans PHP. Seules les adresses `http` et `https` sont acceptées. En attendant la vraie page, `reglages.json` garde l'adresse de Google Pacman, et la page d'exemple passe devant.

Dans la page, la ligne `choix` d'une société donne son nom dans `reglages.json`.

Les modèles permis par société, les adresses et le mode sobre se règlent dans `generateur-signature-config.js`, à côté de la page : voir la [documentation de la page](../GENERATEUR-SIGNATURE.md).

## Outlook classique

- La signature est dans `%APPDATA%\Microsoft\Signatures` : un `.htm`, un `.txt` et un dossier `_files` avec les logos. Le GIF garde son animation. Pas besoin de droits administrateur.
- Relancer l'étape remplace la signature de la même société. Une signature faite à la main avec le même nom est gardée : la nouvelle s'appelle alors `Nom (generateur)`.
- **Par défaut** : pour les nouveaux mails et les réponses du compte dont l'adresse est celle de la page, sinon de tous les comptes du profil. Outlook doit avoir été ouvert et configuré une fois ; sinon la page le dit.
- La mise par défaut coupe aussi les **signatures gardées en ligne** pour Outlook classique (`DisableRoamingSignatures` dans `HKCU\Software\Microsoft\Office\16.0\Outlook\Setup`) : avec elles, Outlook n'accepte pas une signature du PC par défaut. Sans la case, ce réglage n'est pas touché et la signature se trouve dans **Insertion > Signature**.
- Si Outlook est ouvert, le fermer et le rouvrir.

## Échange avec la page

Une page web ne peut pas écrire sur le PC. L'étape la sert donc elle-même sur `127.0.0.1`, avec un port et un jeton différents à chaque ouverture, et reçoit la signature par ce chemin. Rien ne passe par le réseau, aucun autre PC ne peut s'y connecter, et tout s'arrête avec la fenêtre.
