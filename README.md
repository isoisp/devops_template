# AoYin DevOps 与 Copilot IP 样例

这是一套可复用的 GitHub 与 Azure 模板，只描述 **一个 Azure Container Apps 智能体应用栈**。[Bicep](infra/bicep/main.bicep) 和 [Terraform](infra/terraform/main.tf) 创建的是同一组资源。两套里只选一套。它们不是两个环境，也不是虚拟机 `kb-platform` 那套设计。

## 1. 拷贝到目标仓库

把 `devops_and_copilot_ip_samples` 的**内容**拷到消费者仓库根目录，下面这些路径才能保持有效：

- `infra/bicep/main.bicep`
- `infra/terraform/`
- `.github/workflows/`
- `bootstrap-github-enterprise-repo.ps1`

不要把本目录再套进另一层文件夹。工作流从仓库根目录调用 `infra/bicep/...` 和 `infra/terraform`。

在依赖代码所有者审批之前，把 `.github/CODEOWNERS` 里的占位团队 `@aoyin-enterprise/platform-owners` 换成真实的平台团队。这个名字不是真人。

## 2. 只选一个 IaC 目录

| | Bicep `infra/bicep/` | Terraform `infra/terraform/` |
| --- | --- | --- |
| 配合哪些工作流 | `ci-cd-ghas-azure-aca.yml`、`rollback-aca.yml`，以及 IaC 的 `what-if` | `deploy-terraform.yml`，以及 IaC 的 `plan` |
| 名称后缀 | Bicep `uniqueString` | 同一组输入的 13 位 SHA-1 |
| 生产可用区冗余 | `zoneRedundant` 默认为 true，此时必须提供 `infrastructureSubnetId`。子网要事先委托给 `Microsoft.App/environments`。本模板不创建虚拟网络。 | 同样默认为 true，并且**必须**提供 `infrastructureSubnetId`。提供程序 4.78.0 会拒绝没有子网的可用区冗余。本栈不创建虚拟网络。 |
| 状态 | Azure 部署历史 | 仓库里没有提交 backend。重复 apply 之前要自己加上。 |
| 示例输入 | `infra/bicep/main.bicepparam` | `infra/terraform/terraform.tfvars.example` |

不要把两套都部署进同一个资源组。后缀不同，第二次部署会再创建一套资源。

两套都部署到**已有**资源组，都不会创建资源组。

共同资源：用户分配托管标识、Log Analytics 和工作区模式的 Application Insights、Key Vault（RBAC、软删除 90 天、清除保护）、Container Apps 环境，以及 Container App。入口为外部、端口 8080。探针为 `/healthz`（15 秒）和 `/readyz`（10 秒）。缩放规则为 HTTP，并发 50。环境变量为 `APPLICATIONINSIGHTS_CONNECTION_STRING` 和 `AZURE_CLIENT_ID`。输出为 `appFqdn` 和 `appInsightsName`。

生产默认值：可用区冗余，最少 2 个副本，最多 15 个，日志保留 60 天。非生产：最少 0 个，最多 3 个，保留 30 天。

## 3. 消费者仓库里必须已经有的内容

本样例没有应用源码。`ci-cd-ghas-azure-aca.yml` 假定消费者仓库根目录已经有：

- 带 `package.json` 和 `package-lock.json` 的 Node.js 应用（工作流执行 `npm ci`、`npm run lint`、`npm test`，并用 `cache: npm`）
- 一个 Dockerfile

不要为了让 `npm ci` 通过而把这些文件加到本目录。CodeQL、密钥扫描、IaC 工作流、Terraform 部署和回滚都不需要它们。

## 4. 初始化 GitHub 仓库

需要已登录 GitHub Enterprise 的 `gh`。先改 `.github/CODEOWNERS`，再跑脚本。脚本会打开代码所有者评审；占位团队不存在时，拉取请求无法合并。

```powershell
.\bootstrap-github-enterprise-repo.ps1 -Org "aoyin-enterprise" -Repo "order-agentic-api" -ApproverUserId 12345678
```

脚本在仓库不存在时创建它，打开 Advanced Security、密钥扫描和推送保护，打开 Dependabot 警报和安全更新，创建 `staging` 环境，并创建需要审批人且只允许受保护分支部署的 `production` 环境。它还会创建 `main` 规则集：禁止删除、禁止强推、一次批准评审、代码所有者评审，以及下面列出的状态检查。

`-ApproverUserId` 可选。还不知道用户 id 时传 `0`，先不设审批人。`-Visibility` 默认 `private`。

## 5. Azure 登录变量和资源组

工作流使用 `azure/login@v2` 和 OIDC。设置的是 GitHub **变量**，不是机密：

| 变量 | 用途 |
| --- | --- |
| `AZURE_CLIENT_ID` | dev 和 staging |
| `AZURE_TENANT_ID` | 所有环境 |
| `AZURE_SUBSCRIPTION_ID` | dev 和 staging |
| `AZURE_PROD_CLIENT_ID` | production |
| `AZURE_PROD_SUBSCRIPTION_ID` | production |
| `AZURE_PROD_INFRASTRUCTURE_SUBNET_ID` | 生产 Bicep 部署和回滚。已有子网的资源 ID，且已委托给 `Microsoft.App/environments` |
| `ACR_NAME` | 黄金路径推送镜像时使用的注册表名称，不含域名 |
| `IMAGE_NAME` | 黄金路径里的镜像仓库名，例如 `order-agentic-api` |

不要在仓库或 tfvars 里保存 `AZURE_CREDENTIALS`、客户端机密或连接字符串。

部署前先建好这些资源组。工作流沿用黄金路径里的东亚名称：

| 环境 | 资源组 | GitHub 环境 |
| --- | --- | --- |
| dev | `rg-agentic-dev-ea` | `staging`（仅用于 IaC 预览） |
| staging | `rg-agentic-staging-ea` | `staging` |
| prod | `rg-agentic-prod-ea` | `production`（需审批） |

联合凭据必须信任本仓库的 `main` 分支（`repo:<org>/<repo>:ref:refs/heads/main`）。生产 Bicep 读取变量 `AZURE_PROD_INFRASTRUCTURE_SUBNET_ID`。生产 Terraform 在工作流输入 `infrastructureSubnetId` 里要同一类子网 ID。样例里没有默认注册表，不设置 `ACR_NAME` 和 `IMAGE_NAME` 时，镜像作业会在登录前失败。

## 6. 工作流

### CI-CD-GHAS-Azure-ContainerApps

文件：`.github/workflows/ci-cd-ghas-azure-aca.yml`

在推送到 `main`、对 `main` 的拉取请求，以及 `workflow_dispatch` 时运行。没有输入。

1. **Build & Unit Test** — Node 22，`npm ci`、lint、test，然后对 `infra/bicep/main.bicep` 执行 `az bicep build`。
2. **GHAS CodeQL & SCA Gate** — 拉取请求上做依赖审查（高危以及 GPL-3.0/AGPL-3.0 会失败），并对 `javascript-typescript` 跑 CodeQL。
3. **Build Image & Attest SBOM** — 只在 `main` 上运行，拉取请求不跑。OIDC 登录，`docker build` 并推到 `ACR_NAME` 指定的注册表，生成 SPDX SBOM。需要 Dockerfile，以及变量 `ACR_NAME`、`IMAGE_NAME`。
4. **Deploy to Azure Staging** — Bicep what-if，然后创建，再 `curl /healthz`。GitHub 环境 `staging`。资源组 `rg-agentic-staging-ea`。
5. **Deploy to Azure Production (Multi-AZ)** — 依赖 staging 作业。GitHub 环境 `production`。资源组 `rg-agentic-prod-ea`，参数为 `environmentName=prod`、`zoneRedundant=true`、`minReplicas=2`，以及变量 `AZURE_PROD_INFRASTRUCTURE_SUBNET_ID` 传入的 `infrastructureSubnetId`，然后 `curl /healthz`。

### CodeQL

文件：`.github/workflows/codeql.yml`

推送和对 `main` 的拉取请求。没有输入。矩阵：`actions`、`javascript-typescript`、`python`，全部 `build-mode: none`。这是额外门禁，不会从黄金路径里删掉 CodeQL。仓库里没有 `.py` 文件时，`Analyze (python)` 跳过扫描并成功；有 Python 源码时会扫描。作业名不变。

### 密钥扫描

文件：`.github/workflows/secret-scanning.yml`

推送和对 `main` 的拉取请求。没有输入。下载 gitleaks `8.30.1` 的 linux x64 包，核对官方 SHA-256，再执行 `gitleaks detect --redact`。有发现则作业失败。

### IaC

文件：`.github/workflows/iac.yml`

对 `main` 的拉取请求：`az bicep build`，以及 `terraform fmt -check`、`terraform init -backend=false`、`terraform validate`。不登录 Azure，也不 apply。

`workflow_dispatch`（不 apply）：

| 输入 | 是否必填 | 取值 |
| --- | --- | --- |
| `operation` | 是 | `plan`（Terraform）或 `what-if`（Bicep） |
| `environmentName` | 是 | `dev`、`staging`（默认）、`prod` |
| `containerImage` | 是 | 只用于渲染预览的镜像引用 |
| `workloadName` | 是 | 默认 `agenticapi` |
| `resourceGroupName` | 否 | 留空则使用 `rg-agentic-<env>-ea` |
| `infrastructureSubnetId` | 生产 `plan` 和生产 `what-if` 时必填 | 已有子网的资源 ID |
| `location` | 否 | 留空则使用资源组所在区域 |

`prod` 使用 GitHub 环境 `production` 和生产 OIDC 变量。`dev` 和 `staging` 使用环境 `staging` 和非生产变量。生产 `plan` 和生产 `what-if` 在子网 ID 为空时会直接失败。

### Deploy Terraform ACA

文件：`.github/workflows/deploy-terraform.yml`

仅 `workflow_dispatch`。拉取请求不会 apply。

| 输入 | 是否必填 | 用途 |
| --- | --- | --- |
| `containerImage` | 是 | 要部署的镜像 |
| `workloadName` | 是 | 默认 `agenticapi` |
| `infrastructureSubnetId` | 是 | 只给生产用，因为生产要开可用区冗余 |

**Terraform plan and apply staging** 先跑（环境 `staging`，资源组 `rg-agentic-staging-ea`，非生产副本默认值）。**Terraform plan and apply production** 依赖该作业（环境 `production`，资源组 `rg-agentic-prod-ea`，`zoneRedundant=true`，最少 2、最多 15）。每个作业都先把 plan 存成文件再 apply 这份 plan，然后 `curl /healthz`。

如果 `infra/terraform` 里没有 `backend "..."` 块，作业会告警并使用 `terraform init -backend=false`。这份状态会随运行器消失。第二次运行之前，请加上远程 backend（OIDC / Azure AD，不要用存储密钥）。

### Rollback ACA

文件：`.github/workflows/rollback-aca.yml`

仅 `workflow_dispatch`。

| 输入 | 是否必填 | 用途 |
| --- | --- | --- |
| `containerImage` | 是 | 要恢复的上一个镜像标签 |

必须先通过 GitHub 环境 `production` 的审批。作业用生产 OIDC 登录，做 Bicep what-if，再通过 `infra/bicep/main.bicep` 重新部署，参数为 `environmentName=prod`、`zoneRedundant=true`、`minReplicas=2`，子网来自变量 `AZURE_PROD_INFRASTRUCTURE_SUBNET_ID`，然后 `curl /healthz`。这是标准变更回退：回到同一架构的上一个修订，不是新设计。

## 7. 本地校验

Bicep（不需要登录 Azure）：

```bash
az bicep build --file infra/bicep/main.bicep --stdout
```

Terraform 在 `infra/terraform` 下执行（不需要登录 Azure）。需要 Terraform `>= 1.9`，以及已提交的 `azurerm` `4.78.0` 锁文件：

```bash
terraform fmt -check -recursive
terraform init -backend=false -input=false
terraform validate
```

`terraform validate` 只检查架构。它不会执行生产子网规则。生产 plan 如果没有 `infrastructureSubnetId`，会在任何 apply 之前因该规则失败。

不要在本样例目录里运行 `az deployment group create` 或 `terraform apply`。

## 8. 必需状态检查

`bootstrap-github-enterprise-repo.ps1` 要求下面这些作业名：

- `Build & Unit Test`
- `GHAS CodeQL & SCA Gate`
- `Analyze (actions)`
- `Analyze (javascript-typescript)`
- `Analyze (python)`
- `Scan for secrets`

如果第一次运行后，规则集选择器里的检查名带了工作流前缀，把那一串原文抄进脚本。

## 9. 不要做

- 不要提交密钥、PAT、客户端机密、连接字符串或真实订阅 ID。`main.bicepparam` 和 `terraform.tfvars.example` 只是占位符。不要提交 `terraform.tfvars`、`*.auto.tfvars`、状态文件或 `.terraform/`。
- 如果 `az bicep build` 写出了 `infra/bicep/main.json`，不要提交。它是生成文件，已被 gitignore。
- 不要在本样例目录里 apply。
- 不要把 Bicep 和 Terraform 部署进同一个资源组。
- 不要在没有已有子网 ID 的情况下跑生产 Bicep 或生产 Terraform。生产默认开启可用区冗余。Bicep 用变量 `AZURE_PROD_INFRASTRUCTURE_SUBNET_ID`，Terraform 用工作流输入 `infrastructureSubnetId`。子网必须已经委托给 `Microsoft.App/environments`。两套模板都不创建虚拟网络。
- 不要把 `@aoyin-enterprise/platform-owners` 当成真实所有者。请替换它。

## 10. 各文件对应的实践文档

| 路径 | 对应实践 |
| --- | --- |
| `infra/bicep/`、`infra/terraform/` | `1.1_4_d_实践_Agentic_DevOps_Accelerator.md`（可重复 IaC）和 `1.1_4_b_实践_Change_Control_Process.md` |
| `ci-cd-ghas-azure-aca.yml` | 加速器黄金路径、`1.1_4_a_实践_DevOps_Governance_Model.md`、`1.1_3_b_章程_GHAS_GHAzDO_DevSecOps_Readiness_Plan.md` |
| `codeql.yml`、`secret-scanning.yml` | GHAS 就绪计划。CodeQL 是额外门禁，不是替换。 |
| `iac.yml`、`deploy-terraform.yml` | 变更控制：先预览，再预发，再生产审批 |
| `rollback-aca.yml` | 变更控制中的标准变更：回到上一修订，不是新架构 |
| `CODEOWNERS`、bootstrap 规则集 | 治理模型中的代码所有者评审 |
| `copilot-instructions.md` | `1.1_3_c_章程_GitHub_Copilot_Practice_Charter.md` |
| `dependabot.yml` | 治理模型和 GHAS 计划中的依赖审查 |
| `bootstrap-github-enterprise-repo.ps1` | `1.1_3_a_章程_DevOps_Practice_Charter.md` 和治理模型 |