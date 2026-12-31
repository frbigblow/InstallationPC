# 020-debloat : Debloat

Phase 3, script [`InstallationPCData/scripts/phase3/020-debloat.ps1`](../../InstallationPCData/scripts/phase3/020-debloat.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Allège Windows pour **tous les utilisateurs**, présents et futurs.

| Sujet | Effet |
|---|---|
| Applis préinstallées | Jeux, Bing, Solitaire, Hub Office, Xbox, applis sponsorisées : supprimées |
| Edge | Sans pubs, Copilot, achats ni écran de bienvenue. Edge reste installé |
| Widgets | Coupés |
| Pubs et suggestions | Contenus sponsorisés, suggestions et résultats web du menu Démarrer coupés |
| Écran « Finalisons la configuration de votre PC » | Ne s'affiche plus |
| Recall | Indisponible (Windows 11) |

- **Édition Pro :** Windows Pro ignore certaines stratégies contre les pubs. Les mêmes réglages sont donc écrits aussi dans le profil de chaque utilisateur et dans le profil Default.
- **Widgets :** Windows 11 récent empêche les scripts d'écrire la stratégie qui les coupe. L'étape supprime donc l'appli Widgets. Sous Windows 10, si Windows refuse aussi, un avertissement demande de couper *Actualités et champs d'intérêt* par GPO.
- **Windows à la une :** l'étape ne pose pas, et retire, les stratégies `DisableCloudOptimizedContent` et `DisableWindowsSpotlightFeatures`. Avec la première, le [choix du fond d'écran](utilisateur-010-fond-ecran.md) donnait l'image par défaut de Windows.
- **Recherche :** la recherche Windows ne montre plus les fichiers en ligne du compte Microsoft 365. Pour les garder, retirer `IsAADCloudSearchEnabled` du script.
- **GPO :** les stratégies du domaine passent avant ces réglages.
- OneDrive n'est pas touché.

L'étape ne pose pas de question et ne redémarre pas le PC. Un réglage qui échoue donne un avertissement avec son nom, et les autres continuent. Chaque valeur écrite est dans le journal, en lignes DEBUG. L'étape peut être relancée sans risque.
