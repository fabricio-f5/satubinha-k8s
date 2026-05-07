# satubinha-k8s

Infraestrutura Kubernetes para a aplicação Satubinha, composta por API Node.js, frontend Nginx, banco PostgreSQL e job de migration com Flyway. Inclui manifests K8s puros (pasta `k8s/`) e Helm chart (pasta `satubinha-app-helm/`).

## Estrutura do projeto

```
satubinha-k8s/
├── dirDocker/              # Dockerfiles e docker-compose para desenvolvimento local
│   ├── api/                # API Node.js
│   ├── front/              # Frontend estático (Nginx)
│   ├── database/           # PostgreSQL customizado
│   └── migrate/            # Job de migration (Flyway)
├── k8s/                    # Manifests Kubernetes raw
│   ├── api/
│   ├── db/
│   ├── front/
│   └── migrate/
└── satubinha-app-helm/     # Helm Chart
    ├── Chart.yaml
    ├── values.yaml          # Valores padrão (sem senhas)
    ├── values-dev.yaml      # Overrides para dev
    ├── values-prod.yaml     # Overrides para prod
    └── templates/
        ├── api/             # Deployment + Service da API
        ├── db/              # Secret + StatefulSet + Service do banco
        ├── front/           # Deployment + Service do frontend
        └── jobs/            # Job de migration (hook post-install/upgrade)
```

## Pré-requisitos

- `kubectl` configurado apontando para o cluster (ex: AWS EKS via `k8sadmin-aws`)
- `helm` >= 3.x
- Imagens publicadas no registry (ex: ECR)

## Deploy com Helm

### Dev

```bash
helm upgrade --install satubinha ./satubinha-app-helm \
  -f satubinha-app-helm/values-dev.yaml \
  --set db.password=<senha_do_banco>
```

### Prod

```bash
helm upgrade --install satubinha ./satubinha-app-helm \
  -f satubinha-app-helm/values-prod.yaml \
  --set db.password=<senha_do_banco>
```

> **Atenção:** Nunca passe senhas em `values.yaml` ou `values-prod.yaml`. Use `--set db.password=...` ou um external secrets manager (AWS Secrets Manager + External Secrets Operator).

### Dry-run (verificação antes de aplicar)

```bash
helm upgrade --install satubinha ./satubinha-app-helm \
  -f satubinha-app-helm/values-dev.yaml \
  --set db.password=teste \
  --dry-run
```

## Configurações principais (`values.yaml`)

| Chave | Padrão | Descrição |
|---|---|---|
| `global.environment` | `dev` | Label de ambiente aplicada em todos os recursos |
| `imagePullPolicy` | `IfNotPresent` | Política de pull das imagens |
| `api.image` / `api.tag` | `satubinha-app-api:1.0` | Imagem da API |
| `front.image` / `front.tag` | `satubinha-app-front:1.0` | Imagem do frontend |
| `db.image` / `db.tag` | `satubinha-app-db:1.0` | Imagem do banco |
| `db.database` | `satubinha` | Nome do banco de dados |
| `db.user` | `postgres` | Usuário do banco |
| `db.password` | `""` | **Obrigatório via `--set`** |
| `db.port` | `5432` | Porta do banco |
| `migrate.image` / `migrate.tag` | `satubinha-app-migrate:1.0` | Imagem do job de migration |

## Componentes

### API (`templates/api/`)
- **Deployment** com readiness/liveness probes em `/health`
- **Service** ClusterIP na porta `4000`
- Credenciais do banco injetadas via `secretKeyRef` (referencia o Secret `db-secret`)

### Frontend (`templates/front/`)
- **Deployment** Nginx servindo na porta `8080` (containerPort)
- **Service** ClusterIP porta `80` → targetPort `8080`

### Banco de Dados (`templates/db/`)
- **Secret** `db-secret` com usuário, senha, nome e porta do banco
- **StatefulSet** PostgreSQL com PVC de `1Gi`
- **Service** headless ClusterIP para acesso interno pelo nome `db`

### Migration (`templates/jobs/`)
- **Job** Flyway executado como hook `post-install,post-upgrade`
- Lê credenciais via `secretKeyRef` do `db-secret`
- Aponta para `jdbc:postgresql://db:<port>/<database>`

## Acessando o frontend

Todos os services são `ClusterIP` (internos ao cluster). Para acessar pelo browser use `port-forward`.

### Somente localhost

```bash
kubectl port-forward service/front 8080:80
```

Acessa em: **http://localhost:8080**

### Outras máquinas da rede (via IP da VM)

```bash
kubectl port-forward service/front 8080:80 --address 0.0.0.0
```

Para descobrir o IP da VM:

```bash
ip addr show | grep "inet " | grep -v 127.0.0.1
```

Acessa de qualquer máquina da rede em: **http://\<IP-DA-VM\>:8080**

> O comando `port-forward` fica rodando em primeiro plano. `Ctrl+C` para encerrar.

## Desenvolvimento local (Docker Compose)

```bash
cd dirDocker
docker compose up
```

## Segurança

- Senhas **nunca** são commitadas no repositório
- O Secret `db-secret` é gerado pelo Helm a partir do valor `--set db.password=...`
- Para produção, recomenda-se External Secrets Operator integrado ao AWS Secrets Manager
