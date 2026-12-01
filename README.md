# Transport de marchandises — Projet 5 WS / QL

Quatre backends Spring Boot, un frontend React et la base PostgreSQL **réelle de l’équipe sur Neon**. Les échanges entre services passent par REST / JSON et sont protégés par Keycloak.

## Démarrer après un clone

Prérequis : **Docker Desktop démarré**, avec Docker Compose et les conteneurs Linux. Java, Maven et Node.js sont utilisés dans les images : inutile de les installer pour ce démarrage. Une connexion Internet est nécessaire pour Neon et pour télécharger les images au premier build. Prévoir environ 6 Go disponibles pour Docker.

```powershell
git clone https://github.com/UssamaRei/transport-marchandises-ws.git
cd transport-marchandises-ws
```

**Configuration privée, une seule fois sur chaque ordinateur :** obtenir auprès de l’équipe les quatre fichiers `camions_app.env`, `chargements_app.env`, `bons_app.env` et `transports_app.env`. Les placer dans `Desktop/Neon-WS-Credentials`, puis lancer :

```powershell
.\configurer-neon.ps1
```

Pour un autre dossier : `.\configurer-neon.ps1 -CredentialsDirectory "C:/chemin/connexions"`.
Le script importe les connexions Neon et crée les secrets locaux Keycloak dans `.env` et `.secrets/auth.env`, ignorés par Git. Il ne se connecte pas à Neon et ne modifie pas son schéma. Hors PowerShell, copier `.env.example` vers `.env` et renseigner les mêmes valeurs privées et les secrets Keycloak.

**Ensuite, une seule commande :**

```sh
docker compose up --build -d
```

Attendre la fin du démarrage, puis ouvrir **http://localhost:5173**. Le premier build et le premier démarrage Keycloak prennent plusieurs minutes. Vérifier les six services avec `docker compose ps` : ils doivent être `healthy`.

## Se connecter

Les comptes sont créés dans le Keycloak local de cet ordinateur :

| Utilisateur | Rôle | Mot de passe privé dans `.env` |
|---|---|---|
| `agent-ws` | AGENT : opérations métier | `WS_AGENT_PASSWORD` |
| `lecteur-ws` | LECTEUR : consultation | `WS_LECTEUR_PASSWORD` |
| `admin-ws` | ADMIN | `WS_ADMIN_PASSWORD` |

Les mots de passe sont aléatoires, sans valeur publique par défaut. Ouvrir son propre fichier `.env` pour lire la valeur nécessaire. Les jetons sont locaux à chaque ordinateur ; les données métier sont partagées sur Neon.

Keycloak : http://localhost:8090 ; console http://localhost:8090/admin/ (`admin`, mot de passe `KEYCLOAK_ADMIN_PASSWORD`).

## Ce que lance Docker

- **Frontend** compilé et servi par Nginx sur 5173 ; les appels `/api/v1/` sont transmis aux backends.
- **Camions** sur 8081, **Chargements** sur 8082, **Bons** sur 8083 et **Transports** sur 8084, construits depuis leurs sources Maven.
- **Keycloak** sur 8090, avec le realm et le thème du projet.
- **Aucune base métier locale** : les quatre services utilisent leurs comptes SQL limités dans la base Neon commune. Les tables et migrations doivent déjà y exister.

Les ports sont liés à `127.0.0.1` : utiliser `localhost` sur l’ordinateur qui exécute Docker. Chaque étudiant lance sa propre pile et configure les connexions privées, ou consulte une instance hébergée séparément par l’équipe.

## Arrêter, relancer, diagnostiquer

```sh
docker compose down
docker compose up --build -d
docker compose logs --tail=80 chargements
```

`down` conserve les comptes Keycloak dans un volume. **Ne pas supprimer ce volume pour changer un simple mot de passe** : l’import du realm ne met pas à jour les comptes déjà créés. Conserver les secrets locaux associés au volume ; utiliser la console Keycloak pour les modifications.

Si un port est occupé, arrêter l’ancienne pile locale dans Docker Desktop. Si un backend échoue, vérifier les connexions privées, l’accès réseau à Neon et le schéma existant ; aucune création de table n’est tentée au démarrage.

**Les créations, modifications et suppressions faites dans l’interface concernent la vraie base commune et sont visibles par l’équipe.** Utiliser d’abord `lecteur-ws` pour découvrir l’application. Ne pas lancer la campagne d’intégration destructive sur Neon : elle possède [sa base isolée](tests/integration/README.md).

Vérification facultative en lecture seule (Python 3) : `python tests/check-docker-neon.py`. Ce contrôle vérifie les connexions et les rôles sans modifier les données métier.

## Répartition et documentation

| Étudiant | Module | Guide |
|---|---|---|
| IBNAHMAD Hassan | Camions | [Fonctions et API](services/flotte/README.md) |
| SINA Oussama | Chargements | [Fonctions et API](services/chargements/README.md) |
| AIT LAHMOUS Hmad | Bons | [Fonctions et API](services/bons/README.md) |
| CHAMMAKH Ayoub | Transports | [Fonctions et API](services/transports/README.md) |

```mermaid
flowchart LR
    C[Chargements] -->|Vérifier le camion| F[Camions]
    B[Bons] -->|Lire le chargement validé| C
    T[Transports] -->|Lire le bon et confirmer la réception| B
    T -->|Réserver et libérer le camion| F
```

[Diagramme de classes](docs/diagramme-classes.md) · [Base et comptes SQL](database/README.md) · [Authentification](auth/README.md) · [Frontend](frontend/README.md)

Les scripts `demarrer-local.ps1` et les fichiers `compose.auth.yaml` / `compose.local.yaml` restent disponibles pour le développement avec les JAR et le serveur Vite sur l’hôte. Le Compose par défaut construit tout dans Docker.

Pour contribuer : créer une branche, puis une pull request vers `main`. Ne jamais committer `.env` ni les fichiers de connexion.
