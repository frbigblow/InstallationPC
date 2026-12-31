# 045-ecran-verrouillage : Écran de verrouillage

Phase 3, script [`InstallationPCData/scripts/phase3/045-ecran-verrouillage.ps1`](../../InstallationPCData/scripts/phase3/045-ecran-verrouillage.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Met l'image de l'écran de verrouillage pour tous les utilisateurs du PC, présents et futurs, et les empêche d'en changer. Elle ne pose pas de question et peut être relancée sans risque.

## Choisir l'image
Les images sont dans `InstallationPCData/ecran-verrouillage`, en `.jpg` ou `.png`, 1920 x 1080 ou plus. `verrouillage-modele.jpg` est un modèle, avec son dessin modifiable `verrouillage-modele.svg`.

1. **Sur un PC** : Paramètres, **Options de préparation**, liste **Écran de verrouillage**. Le choix compte au prochain passage de l'étape.
2. **Pour tous les PC** : `reglages.json`, utilisé tant que la liste est sur « Par défaut » :

```json
"EcranVerrouillage": { "Image": "verrouillage-modele.jpg" }
```

**Aucun** dans la liste, ou `Image` vide dans `reglages.json` : l'étape ne met rien, et retire l'image et le blocage qu'elle avait mis.

## À savoir
- **Pour remplacer une image, donner un nouveau nom au fichier.** Windows peut garder l'ancienne si le nom est le même.
- Ne pas supprimer l'image du PC : Windows la lit dans ce dossier.
- L'étape écrit la stratégie de Windows (`LockScreenImage`, `NoChangingLockScreen`) et `PersonalizationCSP`, dans `HKLM`. Microsoft ne garantit ces réglages que pour Windows Entreprise et Éducation.
- Testé sous Windows 11 Entreprise. **À vérifier sous Windows Pro et Windows 10** : l'image, et la page « Écran de verrouillage » grisée dans les Paramètres.
- Une GPO du domaine qui règle l'écran de verrouillage passe devant.
