# 040-cles-registre : Clés de registre

Phase 3, script [`InstallationPCData/scripts/phase3/040-cles-registre.ps1`](../../InstallationPCData/scripts/phase3/040-cles-registre.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Applique tous les fichiers `.reg` du dossier `InstallationPCData\registre`. Pour ajouter une clé, y poser son fichier : le script ne change pas.

| Dossier | Appliqué sous |
|---|---|
| `registre` | Windows 10 et 11 |
| `registre\windows10` | Windows 10 seulement |
| `registre\windows11` | Windows 11 seulement |

Les fichiers passent dans l'ordre alphabétique, ceux du sous-dossier en dernier. S'il n'y en a aucun, l'étape est ignorée.

**Le dépôt est public :** une clé propre à l'entreprise ne doit pas y être. La poser seulement dans le dossier du PC.

## Clés du PC et des utilisateurs
- **`HKEY_LOCAL_MACHINE`** et les autres clés du PC sont appliquées une fois.
- **`HKEY_CURRENT_USER`** est appliqué au profil Default, donc aux futurs utilisateurs, et à chaque utilisateur déjà présent. Exception : Windows ne copie pas `HKEY_CURRENT_USER\Software\Classes` depuis le profil Default. L'étape le signale par un avertissement.
- Un fichier peut contenir les deux, et aussi supprimer une valeur (`"Nom"=-`) ou une clé (`[-HKEY_...]`).

## Résultat
Le journal donne une ligne par fichier. Un fichier refusé donne un avertissement, et les autres continuent. Windows ne signale pas une ligne mal écrite : exporter la clé depuis Regedit plutôt que l'écrire à la main.

L'étape ne pose pas de question et peut être relancée sans risque. **Retirer un fichier n'annule pas ses clés** sur un PC déjà préparé.

## Fichiers du dépôt
| Fichier | Effet |
|---|---|
| `windows10\copier-chemin-acces.reg` | Clic droit sur un fichier ou un dossier : copie son chemin d'accès, entre guillemets, sans la touche Maj. Windows 11 le propose déjà |
| `windows10\mtcuvc.reg` | Ancien curseur de volume. Sans effet sous Windows 11 (essayé en 25H2) |
| `windows11\melangeur-volume.reg` | Ajoute « Mélangeur de volume » au clic droit du Bureau, qui ouvre l'ancienne fenêtre. Pour l'enlever d'un PC, en administrateur : `reg delete HKLM\SOFTWARE\Classes\DesktopBackground\Shell\MelangeurVolume /f` |
| `windows11\peripheriques-et-imprimantes.reg` | Ajoute « Périphériques et imprimantes (classique) » au Panneau de configuration, pour tous les utilisateurs. L'entrée d'origine de Windows reste, et ouvre les Paramètres. Commande directe, même sans la clé : `explorer.exe shell:::{A8A91A66-3A7D-4424-8D24-04E180695C7A}` |
