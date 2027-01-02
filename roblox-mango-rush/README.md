# Coin Runner (jeu Roblox)

Une course sans fin dans le style de Subway Surfers, mais a l'envers : il faut
**esquiver les pieces** le plus longtemps possible. Un minuteur tourne en haut a gauche ;
toucher une piece l'arrete, mais la course continue jusqu'au prochain choc. Tu joues un
personnage humain anime.

## Lancer le jeu

Il faut un **PC ou un Mac** avec **Roblox Studio** (gratuit, https://create.roblox.com).

1. Telecharge `CoinRunner.rbxlx`.
2. Double-clique dessus : il s'ouvre dans Roblox Studio.
3. Appuie sur **Play**.

Pour y jouer sur telephone ou avec tes amis : **File** -> **Publish to Roblox**.

Pour tester la sauvegarde et le classement dans Studio, publie le jeu, puis active
**File** -> **Game Settings** -> **Security** -> **Enable Studio Access to API Services**.

## Commandes

| Action | Clavier | Telephone | Manette |
|---|---|---|---|
| Changer de voie | fleches ou Q / D | glisser a gauche / droite | croix ou stick |
| Sauter | fleche haut, Z ou Espace | glisser vers le haut | A |
| Glisser | fleche bas ou S | glisser vers le bas | B |
| Pause | P | bouton II | Start |
| Recommencer | R | | Y |

## Regles

- Le minuteur part au debut de la partie. Ton record, c'est ton meilleur temps.
- Toucher une piece : le minuteur s'arrete, mais tu continues a courir. Saute les pieces basses, glisse sous les hautes, change de
  voie devant les murs de pieces. Il y a toujours un passage.
- Chaque seconde au minuteur rapporte 5 pieces a depenser dans la boutique.
- Percuter un train de face : perdu. Le cogner de cote ou rater une barriere : un choc, l'ecran devient rouge 4 secondes.
  Un autre choc pendant ce temps : perdu.
- Les rampes jaunes menent sur le toit des trains.

## Graphismes

Le fichier active l'eclairage **Realistic** de Roblox et les matieres modernes (brique,
beton, metal rouille, verre). Pour bien les voir, monte la qualite graphique dans le menu
Roblox (**Echap** -> **Parametres** -> **Graphismes**). Sur telephone, le decor est allege
tout seul pour rester fluide.

Le corps humain et les salissures sont dessines par le jeu au lancement. Une fois le jeu
**publie**, Roblox demande d'activer **File** -> **Game Settings** -> **Security** ->
**Allow Mesh / Image APIs** (compte verifie). Sans ce reglage, le jeu marche quand meme, avec un corps
plus simple et des surfaces plus propres.

## Changer le jeu

Dans Studio : **ReplicatedStorage** -> **CoinRunner** -> **Config** (vitesse, saut, prix,
durees...). Le decor est dans **StarterPlayer** -> **StarterPlayerScripts** ->
**CoinClient** -> **World**. La tenue du joueur (couleurs) est en haut de **Runner**.

## Pour les developpeurs

- `src/shared/Sim.luau` : toute la logique, sans aucun objet Roblox.
- Boutique : onglets Capes et Skins. Les prix sont dans `Config.luau`
  (`CAPES`, `SKINS`), les couleurs dans `src/client/Looks.luau`.
- Createur : le compte Roblox qui publie le jeu a l'etiquette "Creator" au-dessus
  de la tete et la cape Creator. Le serveur verifie, personne d'autre ne peut l'avoir.
- Accueil : ville de nuit construite dans `src/client/Lobby.luau` (le site utilise la meme, exportee dans `world.json`).
- Modes de jeu : `Config.MODES`. Seul le mode Normal compte pour le classement ; les autres gardent un record personnel.
- Mode Sol en lave : `LAVA = true` dans `Config.MODES`. Piste dans `Sim:generateLava`, lave dans `World.luau` (Roblox) et `web/lave.js` (site).
- Menu Creator : touche F2 ou « Creator » en bas de l'accueil, seulement pour le createur. Il cherche un pseudo et offre
  (ou reprend) capes, skins et pieces, meme si le joueur est absent. La cape CC,
  pour ceux qui font des lives et des videos, ne s'obtient que par ce menu.
- Echanges : bouton « Echanges » de l'accueil, entre deux joueurs de la meme partie. Regles dans `src/shared/Trade.luau`, appliquees
  par le serveur. Les capes Creator et CC, les cadeaux et les objets payes en Robux ne s'echangent pas. Sur le site
  (`web/echange.js`), c'est un essai avec un robot.
- Un choc est oublie apres `Config.DANGER_TIME` secondes : les bords rouges s'effacent.
- `src/first` : ecran de chargement, affiche avant le reste du jeu.
- `src/client` : affichage, commandes, camera. `src/server` : pieces, boutique, sauvegarde.
- Tests : `luau tests/trade.test.luau` et `luau tests/sim.test.luau` (un robot verifie que les pistes sont franchissables).
- Apres une modification dans `src` : `rojo build -o CoinRunner.rbxlx`.

## Version navigateur

Le dossier `web/` contient le meme jeu pour navigateur (ordinateur et telephone), fait avec three.js.
`sim.js` est la copie exacte de `src/shared/Sim.luau` : si tu changes l'un, change l'autre.
`world.json` contient le decor et le personnage exportes depuis le code Roblox ; `tenues/` contient les autres
skins et capes, charges seulement quand on en a besoin. `three.min.js` est three.js 0.188 reduit a ce que le jeu utilise.
Les pieces y sont gardees dans le navigateur. Le classement (`classement.js`) utilise la base de donnees de la page
publiee sur claude.ai ; ouvert ailleurs, le jeu marche mais sans classement.
Pour le lancer chez toi : `npx serve web`.
