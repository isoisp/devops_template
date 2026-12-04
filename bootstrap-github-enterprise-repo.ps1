<#
.SYNOPSIS
    AoYin Reusable DevOps Environment Setup Script (M-B-1.1 Reusable IP)
    一键初始化企业级 GitHub Enterprise 仓库，自动开启 GHAS Secret Scanning + Push Protection、
    Dependabot 安全更新、staging/production 部署环境与 main 分支强制保护规则集 (Rulesets)。
.EXAMPLE
    .\bootstrap-github-enterprise-repo.ps1 -Org "aoyin-enterprise" -Repo "order-agentic-api" -ApproverUserId 12345678
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Org,
    [Parameter(Mandatory = $true)][string]$Repo,
    [Parameter(Mandatory = $false)][string]$Visibility = "private",
    [Parameter(Mandatory = $false)][int]$ApproverUserId = 0
)

$ErrorActionPreference = "Stop"
$FullRepo = "$Org/$Repo"

Write-Host "==> [1/4] 创建或校验 GitHub Enterprise 仓库: $FullRepo ($Visibility)" -ForegroundColor Cyan
gh repo view $FullRepo *> $null
if ($LASTEXITCODE -ne 0) {
    gh repo create $FullRepo --$Visibility --add-readme
}

Write-Host "==> [2/4] 开启 GitHub Advanced Security: Secret Scanning + Push Protection + Dependabot" -ForegroundColor Cyan
$secPayload = @{
    security_and_analysis = @{
        advanced_security             = @{ status = "enabled" }
        secret_scanning               = @{ status = "enabled" }
        secret_scanning_push_protection = @{ status = "enabled" }
    }
} | ConvertTo-Json -Depth 5
$secPayload | gh api --method PATCH "repos/$FullRepo" --input - | Out-Null
gh api --method PUT "repos/$FullRepo/vulnerability-alerts" | Out-Null
gh api --method PUT "repos/$FullRepo/automated-security-fixes" | Out-Null

Write-Host "==> [3/4] 配置 GitHub Environments: staging (自动) & production (受保护主干 + 审批门禁)" -ForegroundColor Cyan
gh api --method PUT "repos/$FullRepo/environments/staging" | Out-Null

$prodEnvBody = @{
    deployment_branch_policy = @{
        protected_branches     = $true
        custom_branch_policies = $false
    }
}
if ($ApproverUserId -gt 0) {
    $prodEnvBody["reviewers"] = @(@{ type = "User"; id = $ApproverUserId })
}
($prodEnvBody | ConvertTo-Json -Depth 5) | gh api --method PUT "repos/$FullRepo/environments/production" --input - | Out-Null

Write-Host "==> [4/4] 创建 main 主干 Repository Ruleset（禁止直推/强推，强制 PR Review + CI & CodeQL 状态检查）" -ForegroundColor Cyan
$rulesetPayload = @{
    name        = "main-branch-enterprise-protection"
    target      = "branch"
    enforcement = "active"
    conditions  = @{
        ref_name = @{
            include = @("~DEFAULT_BRANCH")
            exclude = @()
        }
    }
    rules = @(
        @{ type = "deletion" },
        @{ type = "non_fast_forward" },
        @{
            type = "pull_request"
            parameters = @{
                required_approving_review_count   = 1
                dismiss_stale_reviews_on_push     = $true
                require_code_owner_review         = $true
                require_last_push_approval        = $false
                required_review_thread_resolution = $true
            }
        },
        @{
            type = "required_status_checks"
            parameters = @{
                strict_required_status_checks_policy = $true
                # Contexts are the job names those workflows publish, not the workflow names.
                # codeql.yml matrix job "Analyze (${{ matrix.language }})" -> the three Analyze lines.
                # secret-scanning.yml job name "Scan for secrets".
                required_status_checks = @(
                    @{ context = "Build & Unit Test" },
                    @{ context = "GHAS CodeQL & SCA Gate" },
                    @{ context = "Analyze (actions)" },
                    @{ context = "Analyze (javascript-typescript)" },
                    @{ context = "Analyze (python)" },
                    @{ context = "Scan for secrets" }
                )
            }
        }
    )
} | ConvertTo-Json -Depth 10

$rulesetPayload | gh api --method POST "repos/$FullRepo/rulesets" --input - | Out-Null
Write-Host "✅ 仓库 $FullRepo 企业级安全与 Agentic DevOps 基线配置完成！" -ForegroundColor Green
