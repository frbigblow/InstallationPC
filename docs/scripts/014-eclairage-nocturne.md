# 014-eclairage-nocturne : Éclairage nocturne

Phase 4, script [`InstallationPCData/scripts/phase4/014-eclairage-nocturne.ps1`](../../InstallationPCData/scripts/phase4/014-eclairage-nocturne.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Allume l'éclairage nocturne de Windows (filtre de lumière bleue) **une seule fois** pour chaque utilisateur du PC, présent ou futur, sous Windows 10 et 11.

- Windows l'allume à la prochaine ouverture de session de chacun, avant d'afficher le Bureau. Une fenêtre noire peut apparaître un instant.
- **Rien ne le rallume ensuite** : chacun peut le couper ou le remettre, dans les paramètres rapides ou dans Paramètres, Système, Affichage.
- L'intensité est celle de Windows par défaut, sans horaires.
- Relancer l'étape ne change rien pour ceux qui l'ont déjà eu.
- Si la carte graphique ou son pilote ne le gère pas, le bouton reste grisé dans Windows.

La méthode est celle du [menu clic droit](035-menu-clic-droit.md) : une commande inscrite dans *Active Setup*. Le format du réglage n'est pas documenté par Microsoft, une mise à jour de Windows peut donc le changer.

**Pour l'annuler avant la prochaine ouverture de session :** supprimer la clé `HKLM\SOFTWARE\Microsoft\Active Setup\Installed Components\InstallationPC-EclairageNocturne`.
