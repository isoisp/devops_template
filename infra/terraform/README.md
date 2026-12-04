# Terraform ACA 智能体应用栈

与 [`../bicep/main.bicep`](../bicep/main.bicep) 部署同一套 Azure Container Apps 工作负载。Bicep 和 Terraform 是二选一，不是两层。不要把两套都应用到同一个资源组。

## 会创建什么

与 Bicep 文件相同的资源：

1. 用户分配托管标识（`id-<workload>-<env>-<suffix>`）。
2. Log Analytics 工作区（`PerGB2018`）和工作区模式的 Application Insights。
3. Key Vault：RBAC 授权、软删除 90 天、清除保护。
4. Container Apps 环境（`cae-<workload>-<env>`）。`zoneRedundant` 为 true 时启用可用区冗余。
5. Container App（`ca-<workload>-<env>`）：外部入口端口 8080，存活探针 `/healthz`（15 秒），就绪探针 `/readyz`（10 秒），HTTP 缩放并发 50，用户分配标识，环境变量 `APPLICATIONINSIGHTS_CONNECTION_STRING` 和 `AZURE_CLIENT_ID`。

省略对应变量时，生产默认值为：可用区冗余、最少 2 个副本、最多 15 个、日志保留 60 天。非生产：最少 0 个、最多 3 个、保留 30 天。默认标记为 `Environment`、`Workload`、`CostCenter=RnD-CloudNative`、`ManagedBy=Terraform-GitHubActions`（Bicep 文件使用 `ManagedBy=Bicep-GitHubActions`）。

输出为 `appFqdn` 和 `appInsightsName`。

名称后缀是资源组 ID、工作负载和环境的 13 位 SHA-1。它是稳定的，但不是 Bicep `uniqueString`，所以不会和已有的 Bicep 部署同名。

## 变量

| Terraform | Bicep | 是否必填 |
| --- | --- | --- |
| `environmentName` | `environmentName`（`dev`、`staging`、`prod`） | 否（默认 `prod`） |
| `workloadName` | `workloadName` | 否（默认 `agenticapi`） |
| `location` | `location` | 否（默认：资源组所在区域） |
| `zoneRedundant` | `zoneRedundant` | 否（默认：仅 `prod` 为 true） |
| `containerImage` | `containerImage` | 是 |
| `minReplicas` | `minReplicas` | 否 |
| `maxReplicas` | `maxReplicas` | 否 |
| `tags` | `tags` | 否 |
| `resourceGroupName` | 部署时的资源组 | 是 |
| `infrastructureSubnetId` | `infrastructureSubnetId` | 开启可用区冗余时必填 |

之所以有 `infrastructureSubnetId`，是因为 Azure 会拒绝没有子网的可用区冗余 Container Apps 环境，提供程序 `4.78.0` 也强制了这一点（`zone_redundancy_enabled` 与 `infrastructure_subnet_id` 为 `RequiredWith`）。Bicep 用同一个参数，同样不创建网络。任何要开可用区的环境（包括生产默认值）都要传入已有子网，并且该子网已委托给 `Microsoft.App/environments`。未开启可用区时，Terraform 不设置 `zone_redundancy_enabled`，因此 dev 和 staging 可以不带子网。

复制 `terraform.tfvars.example` 使用。里面只有占位符。

## Backend

仓库里没有提交 backend 块。校验时 `terraform init -backend=false` 就够了。共享或重复的 plan/apply 之前，请自己加上远程 backend（例如用 OIDC 和 Azure AD 认证的 `azurerm` backend，不要用存储密钥）。不要提交状态。状态里会有 Application Insights 连接字符串，因为 Container App 把它当作普通环境变量接收，这与 Bicep 模板一致。请限制 backend 的访问。

## OIDC

GitHub Actions 使用 `azure/login@v2` 和联合凭据。提供程序从这次登录读取 `ARM_CLIENT_ID`、`ARM_TENANT_ID`、`ARM_SUBSCRIPTION_ID` 和 `ARM_USE_OIDC`。不要在 git 或 tfvars 里设置 `AZURE_CREDENTIALS`、客户端机密或订阅 ID。

`azurerm` 固定为 `4.78.0`。需要 Terraform `>= 1.9`，因为子网校验会读取 `environmentName` 和 `zoneRedundant`。本目录的 `.terraform.lock.hcl` 由对该提供程序版本执行 `terraform init -backend=false` 生成；不要用手写锁文件替换它。

## 校验

```bash
terraform fmt -check -recursive
terraform init -backend=false -input=false
terraform validate
```

不要在本样例目录里运行 `terraform apply`。