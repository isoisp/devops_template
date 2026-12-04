# Bicep ACA 智能体应用栈

与 [`../terraform`](../terraform) 部署同一套 Azure Container Apps 工作负载。Bicep 和 Terraform 是二选一，不是两层。不要把两套都应用到同一个资源组。

## 会创建什么

`main.bicep` 的范围是资源组。它不创建资源组。

1. 用户分配托管标识（`id-<workload>-<env>-<suffix>`）。
2. Log Analytics 工作区（`PerGB2018`）和工作区模式的 Application Insights。
3. Key Vault：RBAC 授权、软删除 90 天、清除保护。
4. Container Apps 环境（`cae-<workload>-<env>`）。`zoneRedundant` 为 true 时启用可用区冗余。
5. Container App（`ca-<workload>-<env>`）：外部入口端口 8080，存活探针 `/healthz`（15 秒），就绪探针 `/readyz`（10 秒），HTTP 缩放并发 50，用户分配标识，环境变量 `APPLICATIONINSIGHTS_CONNECTION_STRING` 和 `AZURE_CLIENT_ID`。

省略对应参数时，生产默认值为：可用区冗余、最少 2 个副本、最多 15 个、日志保留 60 天。非生产：最少 0 个、最多 3 个、保留 30 天。默认标记为 `Environment`、`Workload`、`CostCenter=RnD-CloudNative`、`ManagedBy=Bicep-GitHubActions`（Terraform 使用 `ManagedBy=Terraform-GitHubActions`）。

输出为 `appFqdn` 和 `appInsightsName`。

名称后缀是 Bicep `uniqueString(resourceGroup().id, workloadName, environmentName)`。Terraform 对同一组输入做 13 位 SHA-1。两个后缀不相等，所以两套栈的资源名对不上。

Bicep 设置 `zoneRedundant` 时没有子网参数。Terraform 提供程序在设置可用区冗余之前要求 `infrastructureSubnetId`。这个差别只在 Terraform 一侧。

## 参数

| Bicep | Terraform | 是否必填 |
| --- | --- | --- |
| `environmentName`（`dev`、`staging`、`prod`） | `environmentName` | 否（默认 `prod`） |
| `workloadName` | `workloadName` | 否（默认 `agenticapi`） |
| `location` | `location` | 否（默认：资源组所在区域） |
| `zoneRedundant` | `zoneRedundant` | 否（默认：仅 `prod` 为 true） |
| `containerImage` | `containerImage` | 是 |
| `minReplicas` | `minReplicas` | 否 |
| `maxReplicas` | `maxReplicas` | 否 |
| `tags` | `tags` | 否 |
| 部署时的资源组 | `resourceGroupName` | 部署时必填（`--resource-group`） |
| 无 | `infrastructureSubnetId` | 仅 Terraform，且仅在开启可用区冗余时 |

`main.bicepparam` 是提交在仓库里的示例。它设置了 `environmentName`、`workloadName` 和一个占位的 `containerImage`。里面没有密钥，也没有订阅 ID。

## OIDC

GitHub Actions 通过联合凭据调用 `azure/login@v2`，使用的是 GitHub **变量**（`AZURE_CLIENT_ID`、`AZURE_TENANT_ID`、`AZURE_SUBSCRIPTION_ID`，生产再用 `AZURE_PROD_*`）。不要使用 `AZURE_CREDENTIALS` 或客户端机密。

Application Insights 连接字符串在部署时从资源读出，再传给容器。它不是 git 里的文件。

## 校验和 what-if

在消费者仓库根目录执行：

```bash
az bicep build --file infra/bicep/main.bicep --stdout
az deployment group what-if \
  --resource-group rg-agentic-dev-ea \
  --template-file infra/bicep/main.bicep \
  --parameters infra/bicep/main.bicepparam
```

`what-if` 需要已登录 Azure。`bicep build` 不需要。不要在本样例目录里运行 `az deployment group create`。如果 CLI 写出了 `infra/bicep/main.json`，删掉它；该文件是生成物，已被 gitignore。