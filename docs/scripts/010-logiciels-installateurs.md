# 010-logiciels-installateurs : Logiciels avec installateur

Phase 3, script [`InstallationPCData/scripts/phase3/010-logiciels-installateurs.ps1`](../../InstallationPCData/scripts/phase3/010-logiciels-installateurs.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Installe les logiciels fournis en `.exe` ou `.msi` : antivirus, prise en main à distance, logiciels internes. Les logiciels disponibles dans winget sont dans [`015-logiciels-winget`](015-logiciels-winget.md).

## Où mettre les installateurs
À l'un de ces endroits :
- `InstallationPCData\software`, dans le dossier d'installation (`C:\sources\InstallationPC` par défaut) ;
- `InstallationPCData\software`, à la racine d'une clé ou d'un disque USB, ou dans son dossier `InstallationPC` ;
- le dossier indiqué dans `reglages.json`, qui peut être un partage réseau. Il est lu avec le compte de la session.

Un dossier `InstallationPCData\software` placé à côté de `InstallationPC.ps1` sur la clé USB est copié sur le PC à l'installation du programme : la clé n'est alors plus utile en phase 3. L'ancien nom, `softwares` à côté du programme, marche toujours.

Les installateurs restent ensuite dans `InstallationPCData\software`, lisible par les utilisateurs du PC. S'ils contiennent une clé d'abonnement, les effacer après la préparation.

**Ne jamais mettre un installateur avec une clé d'abonnement, ou propre à l'entreprise, sur un dépôt public.**

## TeamViewer Host et antivirus
Déjà réglés dans `InstallationPCData/scripts/reglages.json`, il suffit de poser leur fichier :

| Logiciel | Où | Installation |
|---|---|---|
| TeamViewer Host | `software\TeamViewer`, un `.exe` | Avec des clics : l'installation silencieuse demande une licence Corporate ou Tensor |
| Antivirus | `software\Antivirus`, n'importe quel `.exe` ou `.msi`. Le plus récent est pris | `.msi` : automatique. `.exe` : avec des clics, sauf si `Arguments` donne ses options silencieuses. Garder le nom du fichier : il peut contenir la clé |

Sans `Detection`, un antivirus déjà installé n'est pas reconnu et sera proposé de nouveau. `Arguments` et `Detection` se remplissent selon l'antivirus, voir [Réglages](#réglages).

La page de téléchargement de TeamViewer crée un lien différent à chaque fois : l'étape ne peut pas la suivre, il faut poser le fichier.

Un installateur posé directement dans `software` est proposé même sans réglage. Dans un sous-dossier, il doit être nommé dans `reglages.json`. WUMT, l'outil de l'étape Windows Update, est ignoré.

## Au début de la phase
Une fenêtre liste les installateurs trouvés, cochés au départ. **Relire le dossier** permet de brancher une clé USB oubliée. Fenêtre fermée : la phase ne démarre pas. S'il n'y a aucun installateur, la question n'est pas posée.

| Installateur | Installation |
|---|---|
| `.exe` sans réglage | Sa fenêtre s'ouvre, il faut cliquer dedans |
| `.exe` avec `Arguments` dans `reglages.json` | Automatique |
| `.msi` | Automatique |

Ceux qui demandent des clics passent en premier. Les autres suivent ensuite sans personne, dans l'ordre de `reglages.json`.

## Réglages
La rubrique `Installateurs` du `reglages.json` placé à côté du programme remplace entièrement celle du dépôt. Exemple :

```json
{
  "Installateurs": {
    "Dossier": "\\\\serveur\\partage\\installateurs",
    "Logiciels": [
      { "Nom": "Prise en main", "Fichier": "Host*.exe", "Detection": "Prise en main*" },
      { "Nom": "Antivirus", "Fichier": "Antivirus\\*.exe", "Arguments": "--silent", "Detection": "Antivirus*", "CodesRedemarrage": [99] }
    ]
  }
}
```

| Réglage | Rôle |
|---|---|
| `Nom` | Nom affiché |
| `Fichier` | Nom du fichier, avec des `*` et son sous-dossier s'il en a un, ou une liste de noms. Le plus récent est pris s'il y en a plusieurs |
| `Adresse` | Lien `https` direct vers le fichier, utilisé si le fichier est absent. Une page web est refusée |
| `Arguments` | Options d'installation silencieuse. Pour un `.msi`, elles s'ajoutent à `/qn /norestart` |
| `Detection` | Nom dans « Applications installées », avec des `*`. Sert à passer un logiciel déjà installé et à vérifier le résultat |
| `CodesOk`, `CodesRedemarrage` | Codes retour en plus de 0, et de 3010 et 1641 |
| `Coche` | `false` pour décocher au départ |

Dans un fichier JSON, chaque `\` s'écrit `\\`.

## Pendant la phase
- Chaque installateur est copié sur le PC sous le même nom, lancé, puis la copie est effacée.
- Un échec est un avertissement : les autres sont installés quand même. Relancer l'étape pour réessayer.
- Une installation automatique de plus de 45 minutes est laissée de côté. Une installation avec des clics attend sans limite.
- Un redémarrage nécessaire est demandé une seule fois, à la fin de `015-logiciels-winget`. Si cette étape est décochée, redémarrer le PC à la main.
- Les clés visibles dans les noms de fichiers sont masquées dans la fenêtre et le journal. Les options et adresses ne sont pas écrites dans le journal.
