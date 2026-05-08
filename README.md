# satubinha-k8s

Infraestrutura Kubernetes para a aplicação Satubinha — API Node.js, frontend Nginx, banco PostgreSQL e migration Flyway. O repositório contém tanto os manifests K8s raw (`k8s/`) quanto o Helm chart (`satubinha-app-helm/`) usado em produção.

## Estrutura

```
satubinha-k8s/
├── dirDocker/                   # Imagens Docker e ambiente de desenvolvimento local
│   ├── api/                     # API Node.js (Express + PostgreSQL)
│   ├── front/                   # Frontend estático servido pelo Nginx
│   ├── database/                # PostgreSQL customizado
│   ├── migrate/                 # Job de migration (Flyway)
│   └── compose.yaml             # Docker Compose para desenvolvimento local
├── k8s/                         # Manifests Kubernetes raw (referência)
│   ├── api/
│   ├── db/
│   ├── front/
│   └── migrate/
└── satubinha-app-helm/          # Helm Chart (usado no deploy)
    ├── Chart.yaml
    ├── values.yaml              # Valores padrão — sem senhas
    ├── values-dev.yaml          # Overrides para dev
    ├── values-prod.yaml         # Overrides para prod — sem senhas
    └── templates/
        ├── api/                 # Deployment + Service
        ├── db/                  # Secret + StatefulSet + Service
        ├── front/               # Deployment + Service
        └── jobs/                # Job de migration (hook post-install/upgrade)
```

## Pré-requisitos

- Docker + Docker Compose (desenvolvimento local)
- `kubectl` apontando para o cluster
- `helm` >= 3.x
- Imagens publicadas no ECR

## Desenvolvimento local

As credenciais do banco são lidas via Docker secrets a partir de arquivos locais. Crie-os antes de subir:

```bash
mkdir -p dirDocker/secrets
echo "postgres"              > dirDocker/secrets/db_user.txt
echo "satubinha"             > dirDocker/secrets/db_name.txt
echo "sua_senha_local"       > dirDocker/secrets/db_password.txt
```

Suba o ambiente:

```bash
cd dirDocker
docker compose up --build
```

| Serviço  | Endereço               |
|----------|------------------------|
| Frontend | http://localhost:8081  |
| API      | http://localhost:4000  |

> Os arquivos `dirDocker/secrets/` estão no `.gitignore` — nunca serão commitados.

## Deploy com Helm

A senha do banco **nunca** fica nos arquivos de values. Sempre fornecida via `--set`:

### Dev (kind / cluster local)

```bash
# Carregar imagens no kind antes do deploy
kind load docker-image satubinha-app-api:1.0     --name satubinha
kind load docker-image satubinha-app-front:1.0   --name satubinha
kind load docker-image satubinha-app-db:1.0      --name satubinha
kind load docker-image satubinha-app-migrate:1.0 --name satubinha

helm upgrade --install satubinha satubinha-app-helm/ \
  -f satubinha-app-helm/values-dev.yaml \
  --set db.password=<senha>
```

### Prod (cluster k8sadmin-aws)

```bash
helm upgrade --install satubinha satubinha-app-helm/ \
  -f satubinha-app-helm/values-prod.yaml \
  --set db.password=<senha>
```

### Dry-run (validar antes de aplicar)

```bash
helm upgrade --install satubinha satubinha-app-helm/ \
  -f satubinha-app-helm/values-dev.yaml \
  --set db.password=teste \
  --dry-run
```

## Acessar o frontend após deploy

### Somente localhost

```bash
kubectl port-forward service/front 8080:80
```

Acessa em: **http://localhost:8080**

### Outras máquinas da rede (via IP da VM)

```bash
kubectl port-forward service/front 8080:80 --address 0.0.0.0
```

Descobrir o IP da VM:

```bash
ip addr show | grep "inet " | grep -v 127.0.0.1
```

Acessa em: **http://\<IP-DA-VM\>:8080**

## Configurações do Helm (`values.yaml`)

| Chave | Padrão | Descrição |
|---|---|---|
| `global.environment` | `dev` | Label de ambiente em todos os recursos |
| `imagePullPolicy` | `IfNotPresent` | `Always` em prod |
| `api.image` / `api.tag` | `satubinha-app-api:1.0` | Imagem da API |
| `front.image` / `front.tag` | `satubinha-app-front:1.0` | Imagem do frontend |
| `db.image` / `db.tag` | `satubinha-app-db:1.0` | Imagem do banco |
| `db.database` | `satubinha` | Nome do banco |
| `db.user` | `postgres` | Usuário do banco |
| `db.password` | `""` | **Obrigatório via `--set`** |
| `db.port` | `5432` | Porta do banco |
| `migrate.image` / `migrate.tag` | `satubinha-app-migrate:1.0` | Imagem do migration |

## Componentes do Helm Chart

### Secret (`templates/db/secret.yaml`)
Gerado pelo Helm com as credenciais fornecidas via `--set`. Todos os outros recursos leem deste Secret via `secretKeyRef` — nenhuma senha em variável direta.

### API (`templates/api/`)
- Deployment com readiness/liveness probes em `/health`
- Service ClusterIP na porta `4000`

### Frontend (`templates/front/`)
- Deployment Nginx na porta `8080` (containerPort)
- Service ClusterIP `80` → `8080`

### Banco de Dados (`templates/db/`)
- StatefulSet PostgreSQL com PVC de `1Gi`
- Service ClusterIP acessível internamente pelo nome `db`

### Migration (`templates/jobs/`)
- Job Flyway executado como hook `post-install` e `post-upgrade`
- Conecta em `jdbc:postgresql://db:<port>/<database>`

## Segurança

- Senhas nunca commitadas — `dirDocker/secrets/` e `k8s/secrets/` estão no `.gitignore`
- Helm chart não possui senha default — deploy falha explicitamente sem `--set db.password`
- Todos os pods leem credenciais via `secretKeyRef` apontando ao Secret `db-secret`
- Para produção: recomenda-se External Secrets Operator com AWS Secrets Manager
