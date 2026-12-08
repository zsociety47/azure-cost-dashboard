# Cost visibility on Azure

## Watch the walkthrough

Not recorded yet.

**Author:** Zeon Stewart, [LinkedIn](LINKEDIN_LINK_HERE)

## At a glance

- **What it is:** a monthly budget on the Azure subscription, plus a workspace that receives the subscription activity log. The budget emails an action group at 25, 50, and 100 percent of 200. It does not stop spending.
- **What's automated:** Terraform creates the resource group, the Log Analytics workspace, the action group, the budget, two Logic App containers, and the diagnostic setting. The HTTP trigger and the Outlook.com email step on `logic-cost` were added in the portal. `./scripts/verify.sh` checks the resources after they exist. `./scripts/teardown.sh` removes them after the resource group name is typed.
- **Why it's secure:** the alert address is not in the repository. State is stored in a shared account with shared keys off, and Terraform signs in with Microsoft Entra. The published outputs are names only.
- **Result:** Laptop apply 26 Nov 2026: 6 added. Sweep deleted the group (`lifetime=1d`). **Live 29 Nov 2026 evening:** group recreated with `lifetime=keep`. `az group exists --name rg-cost-poc-zeon01` printed `true`. `az group show --query tags.lifetime` printed `keep`. Laptop apply: 4 added (group, workspace, action group, Logic App); budget and diagnostic were leftovers. `terraform plan` then printed no changes. `./scripts/verify.sh` 10 PASS. Pipeline-foundation apply: 1 added (GitHub Contributor on the new group). GitHub Plan on [pull request 1](https://github.com/zsociety47/azure-cost-dashboard/pull/1) ran and failed (run `47843843316`): it read the group, then got `401` reading `budget-cost-zeon01` and `403` reading `diag-cost-zeon01`. There is no `Plan:` line. That limit is the group-scoped Contributor role. Pull request 1 is on `main`. The merge skipped Apply.

Part of [Cloud Projects](https://github.com/zsociety47/cloud-projects). Technical details are in [Technical findings](#technical-findings) at the bottom.

The picture below is the reference drawing, redrawn on 7 Dec 2026. Its editable source is `docs/architecture/architecture.svg`. The [Architecture](#architecture) diagram is the live map. If a name disagrees, the Terraform files win.

![Cost visibility on Azure: the budget, action group, Logic App, activity log copy, and what GitHub Actions can reach](docs/architecture/architecture.png)

*The $200 subscription budget calls `ag-cost` at $50, $100, and $200 of actual spend. `ag-cost` emails the owner and calls `logic-cost`, which sends a second email. GitHub Actions reaches the resource group only. The Mermaid under [Architecture](#architecture) is the live map of the files.*

---

## Project Steps

These steps follow the files in the order each one needs the one before it. Have Terraform 1.15 and the Azure command-line interface (CLI) installed, and sign in with `az login` before the first plan.

Set the subscription for the terminal session without writing it into a file:

```bash
export ARM_SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
```

`ARM` is the prefix the Azure Resource Manager provider uses for its environment variables. Read each plan before you type `yes`.

The alert address has no default. Put it in a file named `.env` in this folder. That file is gitignored.

```bash
TF_VAR_alert_email='your-address'
```

Do not commit `.env`.

### Step 1: Sign in and pin the provider

*Automated by `provider.tf` and `versions.tf`.*

1. Confirm the Azure CLI login is the subscription you mean to use.
2. Leave `resource_provider_registrations = "none"`. An apply must not register providers as a side effect.

![Provider block with registrations set to none](docs/images/step-01-provider.png)

### Step 2: Create the resource group

*Automated by `tags.tf` and `resource_group.tf`.*

1. The group name is `rg-cost-poc-zeon01`, in East US.
2. The tags include `lifetime = keep`, `owner`, `project`, and `created`. The nightly delete only removes `lifetime = 1d`. This group stays because GitHub Contributor for the shared pipeline sits on it.

![Resource group tags, including lifetime keep](docs/images/step-02-resource-group.png)

### Step 3: Create the workspace

*Automated by `log_analytics.tf`.*

1. The workspace name is `log-cost`.
2. The pricing is `PerGB2018`, which bills for data ingested. Retention is 30 days. There is no daily reservation.

![Workspace pricing tier Pay-as-you-go, per gigabyte](docs/images/step-03-workspace.png)

### Step 4: Create the action group

*Automated by `action_group.tf`.*

1. The action group name is `ag-cost`. The short name is `costalerts`.
2. One email receiver is named `owner-email`. The address comes from `TF_VAR_alert_email`.

![Action group ag-cost, receivers owner-email and logic-cost](docs/images/step-04-action-group.png)

### Step 5: Create the subscription budget

*Automated by `budget.tf`.*

1. The budget name is `budget-cost-zeon01`. The amount is 200. The grain is monthly. The start date is the first day of November 2026.
2. Alerts fire at 25, 50, and 100 percent of actual spend, and only when spend goes above the line. Each alert contacts `ag-cost`.
3. This budget is not inside the resource group. Deleting the group does not delete it.

![Budget amount 200 USD and alerts at 25, 50, and 100 percent](docs/images/step-05-budget.png)

### Step 6: Create the Logic App container

*Automated by `logic_app.tf`.*

1. The Logic App name is `logic-cost`. The workflow steps are not in Terraform.
2. The published workflow has an HTTP trigger named `When_a_HTTP_request_is_received` and an action named `Send_an_email_(V2)`. The connection is the Outlook.com connector.
3. `ag-cost` has a Logic App receiver named `logic-cost`. The callback address is not in this repository. A budget alert can send two emails: one from `owner-email` and one from this Logic App.
4. `action_group.tf` only has the email receiver. The Logic App receiver was attached by hand, and `ignore_changes` on `logic_app_receiver` tells Terraform to leave it alone.
5. The second picture is the Outlook.com connection named `outlook`. Status is Connected. On 7 Dec 2026 a budget test reached `logic-cost`. `Send_an_email_(V2)` succeeded. The message arrived, and the mail provider placed it in the spam folder.

![logic-cost with an HTTP trigger and Send an email (V2)](docs/images/step-06-logic-app.png)

![Outlook.com connection outlook with status Connected](docs/images/step-06c-outlook.png)

### Step 7: Forward the activity log

*Automated by `diagnostic.tf`.*

1. The diagnostic setting name is `diag-cost-zeon01`.
2. It copies the Administrative, Security, and Policy categories into `log-cost`.
3. This setting is not inside the resource group. Copying these logs can incur ingestion charges.

![Diagnostic setting with the three categories](docs/images/step-07-diagnostic.png)

### Step 8: Check the live resources

*Automated by `./scripts/verify.sh`.*

1. Run the script only after apply has created the resources.
2. Ten lines print. Exit 0 means all ten passed. The script does not print the subscription id or the alert address.

![Verify script with ten PASS lines](docs/images/step-08-verify.png)

### Step 9: Clean up when you're done

*Automated by `./scripts/teardown.sh`.*

1. Type `rg-cost-poc-zeon01`.
2. Read the destroy plan and type `yes`.
3. That removes the group, the budget, and the diagnostic setting. The nightly delete removes only the group.

![Teardown prompt asking for the resource group name](docs/images/step-09-teardown.png)

---

## Automated setup

### Run this as yourself

The names in this repository are the ones I used for my own proof of concept, so leave them as they are. Make your own copy and swap my short name (`zeon`) for yours. The names follow the [naming standard](https://github.com/zsociety47/cloud-projects/blob/main/standards/NAMING-STANDARD.md): type, project or role, environment, then your short name and a number on top-level names only (`rg-cost-poc-zeon01` becomes `rg-cost-poc-ada01`).

| Open this | Do this |
|---|---|
| [`terraform.tfvars.example`](terraform.tfvars.example) | Copy to `terraform.tfvars` (gitignored). Replace `yourname01` and `tags.owner`. If your short name is not `zeon`, also set `budget_name` and `diagnostic_setting_name` in that copy. Do not put the alert address in this file. |
| [`variables.tf`](variables.tf) | Leave this one alone. Its defaults are the names from my own proof. |
| [`backend.tf`](backend.tf) | Leave this one alone if you are using this proof's shared state account. On your own subscription, point it at your state account and your own blob key. |

```bash
cp terraform.tfvars.example terraform.tfvars
```

Create `.env` in this folder. It is gitignored.

```bash
TF_VAR_alert_email='your-address'
```

Then the rest of this section, using the names you just set.

### Sign in

The provider uses the Azure CLI login already on this machine. The subscription id is not stored in a file.

```bash
az login
export ARM_SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
```

You should see the account name you expect. Do not paste the id into a file or into the README.

### Initialize

`backend.tf` points state at the shared account `sttfstatezeon01`, container `tfstate`, blob `cost-dashboard.tfstate`. Shared keys are off, so init signs in with Microsoft Entra.

```bash
terraform init -input=false
```

You should see `Terraform has been successfully initialized!` before you plan. If init fails, stop. Do not apply.

### Plan

```bash
set -a
source .env
set +a
terraform plan -input=false
```

Read the plan. This configuration adds six resources: the group, the workspace, the action group, the budget, the Logic App, and the diagnostic setting. A plan that contains `/subscriptions/` is not a screenshot.

Three resource providers have to be registered by name on a new subscription: `Microsoft.Insights`, `Microsoft.Logic`, and `Microsoft.OperationalInsights`. `Microsoft.Consumption` was already registered. They were registered on 26 Nov 2026, before the first apply here, which is why `resource_provider_registrations` stays `none`. Register them before apply, so the change is visible. An apply must not register them as a side effect.

```bash
az provider register --namespace Microsoft.Insights
az provider register --namespace Microsoft.Logic
az provider register --namespace Microsoft.OperationalInsights
```


### Apply

Do not apply until the plan has been read and the three providers are registered. Apply from the laptop. The GitHub identity is a Contributor on the resource group only. It cannot create the subscription budget or the subscription diagnostic setting.

```bash
terraform apply -input=false
```

Type `yes` only after the plan matches the six resources above. The names that print are `rg-cost-poc-zeon01`, `log-cost`, `ag-cost`, `budget-cost-zeon01`, `logic-cost`, and `diag-cost-zeon01`.

### Verify

Run this only after apply.

```bash
./scripts/verify.sh
```

Ten lines. Exit 0 when all pass. Line 6 passes when month-to-date spend has not crossed 25 percent of 200, because the alert uses `GreaterThan` and this check does not fake a crossing.

### Teardown

```bash
./scripts/teardown.sh
```

Type `rg-cost-poc-zeon01`, then type `yes` for Terraform's own prompt. Nothing is deleted on a mismatched name.

---

## Architecture

The picture above is the reference drawing. The Mermaid below is the live map of the files. Names come from the Terraform.

```mermaid
flowchart LR
    laptop["Your laptop<br/>terraform apply · Azure CLI login"]
    gha["GitHub Actions<br/>wired · group only"]
    inbox["Owner's inbox"]

    subgraph sub["Azure subscription"]
        budget["budget-cost-zeon01<br/>Subscription budget · 200 a month"]
        actlog["Subscription activity log<br/>Administrative · Security · Policy"]
        diag["diag-cost-zeon01<br/>Diagnostic setting"]
        subgraph rg["rg-cost-poc-zeon01"]
            ag["ag-cost<br/>Action group"]
            logic["logic-cost<br/>Logic App · HTTP and email"]
            walk["logic-walkthrough<br/>Logic App · no trigger"]
            law["log-cost<br/>Log Analytics workspace"]
        end
    end

    budget -- "alert at 50 · 100 · 200" --> ag
    ag -- "email" --> inbox
    ag -- "logic app receiver" --> logic
    logic -- "Outlook.com email" --> inbox
    actlog -- "copies events" --> diag
    diag -- "activity logs" --> law
    laptop -- "terraform apply" --> sub
    gha -. "plan and apply · group contents only" .-> rg

    classDef azure fill:#0078d4,stroke:#005a9e,color:#fff
    classDef external fill:#6e7681,stroke:#484f58,color:#fff

    class budget,actlog,diag,ag,logic,walk,law azure
    class laptop,gha,inbox external
```

*Caption: The subscription budget warns the action group at 50, 100, and 200 of actual spend. The action group emails the owner and calls `logic-cost`, which sends a second email through the Outlook.com connection. On 7 Dec 2026 that send succeeded, and the mail provider filed the message as spam. The callback address is not in this repository. `logic-walkthrough` is in the group, has no trigger, and is not connected to the action group. The activity log is copied into a Log Analytics workspace by a subscription diagnostic setting. The budget and that setting sit outside the resource group, so the nightly delete skips them. GitHub Actions can plan and apply what is inside the group. It cannot read the budget or the diagnostic setting.*

How to read this diagram: solid arrows are the path spend alerts and activity logs take. The dashed arrow is GitHub Actions. It reaches the resource group and does not reach the budget or the diagnostic setting. Azure resources are blue. The laptop, GitHub Actions, and the inbox are gray.

---

## Hypothesis

A subscription budget and an activity-log workspace can warn a person before a bill is a surprise, without stopping the spend and without putting the alert address in the repository.

## Success criteria

| # | Criterion | How it is checked | Result |
|---|-----------|-------------------|--------|
| 1 | The group is in East US and has lifetime keep, owner, project, and created | `./scripts/verify.sh` lines 1 and 2 | ✅ 29 Nov 2026 (`keep`) |
| 2 | The workspace is PerGB2018 for 30 days with no reservation | `./scripts/verify.sh` line 3 | ✅ 26 Nov 2026 |
| 3 | The action group has one email receiver and does not print the address | `./scripts/verify.sh` line 4 | ✅ 26 Nov 2026 |
| 4 | The budget is 200, monthly, from 2026-11-01, with three GreaterThan Actual alerts | `./scripts/verify.sh` line 5 | ✅ 26 Nov 2026 |
| 5 | Spend under the first line does not count as a fired alert | `./scripts/verify.sh` line 6 | ✅ 29 Nov 2026 |
| 6 | The group has no policy assignment | `./scripts/verify.sh` line 7 | ✅ 26 Nov 2026 |
| 7 | The Logic App container exists | `./scripts/verify.sh` line 8 | ✅ 26 Nov 2026 |
| 8 | The diagnostic setting sends three categories to `log-cost` | `./scripts/verify.sh` line 9 | ✅ 26 Nov 2026 |
| 9 | `terraform plan` reports no changes after apply | `./scripts/verify.sh` line 10 | ✅ 29 Nov 2026, laptop |

**Live, 26 Nov 2026:** GitHub Plan run `45925153155` on pull request 1 failed. OpenID Connect sign-in, format, init, and validate passed. Plan stopped with `Error: No value for required variable` on `alert_email`. It did not reach the subscription budget or the diagnostic setting. The job did not post a plan comment. Verify did not run.

**Live, 29 Nov 2026 (afternoon):** `az group exists --name rg-cost-poc-zeon01` printed `false`. Keep state group printed `true`. `budget-cost-zeon01` is still listed (subscription scoped; the sweep does not delete it). After `TF_VAR_alert_email` was added as a GitHub secret and passed through the reusable plan job, the same run reran. OpenID Connect, format, init, and validate passed. `TF_VAR_alert_email` was present (masked). Plan failed: `403 AuthorizationFailed` on `Microsoft.Resources/subscriptions/resourceGroups/read` for `rg-cost-poc-zeon01`. GitHub Contributor was on that group; the sweep removed the group and the assignment.

**Live, 29 Nov 2026 (evening):** Recreated the group with `lifetime=keep` so the nightly sweep will not delete it again. Laptop apply: 4 added, 0 changed, 0 destroyed. `tags.lifetime` printed `keep`. Foundation apply: 1 added (`github_pipeline_contributor` on `rg-cost-poc-zeon01`). `./scripts/verify.sh` 10 PASS. GitHub Plan run `46319766705` signed in, had `TF_VAR_alert_email` (masked), and read the group. Plan then failed on the two subscription-scoped resources. `budget-cost-zeon01` returned `401 Unauthorized`. `diag-cost-zeon01` returned `403 AuthorizationFailed` on `Microsoft.Insights/diagnosticSettings/read`. The state lock was released. There was no `Plan:` line. That is the group-scoped Contributor limit. Pull request 1 is on `main`. Apply did not run for that merge. A later push to `main` runs Apply unless the commit message includes `[skip ci]`.

**Live, 2 Dec 2026:** `terraform apply` of the saved plan printed `Apply complete! Resources: 1 added, 0 changed, 0 destroyed.` The added resource is `logic-walkthrough`. `az logic workflow show` printed `state=Enabled`, empty triggers, empty actions. `logic-cost` was not changed.

![logic-walkthrough designer with no trigger](docs/images/step-06b-walkthrough.png)

## What's in this repository

```text
backend.tf                 remote state blob cost-dashboard.tfstate
versions.tf                Terraform ~> 1.15, azurerm 5.10.0
provider.tf                Azure CLI login, no provider registration
variables.tf               names, amounts, and the alert address variable
tags.tf                    lifetime keep and created
resource_group.tf          rg-cost-poc-zeon01
log_analytics.tf           log-cost
action_group.tf            ag-cost
budget.tf                  budget-cost-zeon01
logic_app.tf               logic-cost, empty
walkthrough.tf             logic-walkthrough, extra for the plan demo
diagnostic.tf              diag-cost-zeon01
outputs.tf                 six names, no ids
scripts/verify.sh          ten checks after apply
scripts/teardown.sh        typed name, then terraform destroy
.github/workflows/         callers of the shared plan and apply workflows
terraform.tfvars.example   copy for a later operator
docs/architecture/         architecture.png, .pdf, and the .svg source; the older draft stays beside them
```

## Security choices

- **The alert address is an environment variable.** `alert_email` has no default and is marked sensitive. It is not in `terraform.tfvars.example`.
- **State uses Microsoft Entra, not a storage key.** `use_azuread_auth` is true because the shared account has shared keys off.
- **Outputs are names.** The workspace id contains the subscription id, so it is not an output. The Logic App access endpoint is not the HTTP trigger address, so it is not an output.
- **The GitHub workflow does not set a GitHub environment.** A GitHub environment would change the OpenID Connect subject, and Azure would refuse the sign-in. OpenID Connect is the sign-in that uses a short-lived token instead of a stored password.
- **A push to `main` starts Apply.** The merge that put this README on `main` included `[skip ci]`, so Apply did not run. A later documentation push needs the same marker. Apply would try to change Azure, and the GitHub identity still cannot read the budget or the diagnostic setting.

## Cost

The budget amount of 200 is a warning line, not a charge and not a cap. The workspace bills for gigabytes ingested under `PerGB2018`. Forwarding the subscription activity log can add to that bill. There is no daily reservation. The Logic App `logic-cost` has an HTTP trigger and a Send an email (V2) step, so a budget alert can send a second email. No budget line has been crossed, because spend has stayed under the first line. A test on 7 Dec 2026 reached `logic-cost`. The Outlook.com send succeeded, and the message was delivered. The mail provider filed it as spam. Tear down with `./scripts/teardown.sh` when the proof is finished. The group is tagged `lifetime=keep`, so the nightly delete will not remove it. The budget and the diagnostic setting are subscription scoped and would survive a sweep anyway.

## Going further

- Move the budget and the diagnostic setting into their own Terraform folder that only the laptop applies, so the pull request plan can pass without a wider GitHub role.
- Put the Logic App steps in code, without the callback address, so Terraform describes the whole workflow.
- The 7 Dec 2026 send succeeded through the Outlook.com connector. The message was delivered and filed as spam. Mark that message as not spam so a later alert is not filed the same way.

---

## Technical findings

*For engineers: what was decided while writing the files, and what the first apply printed.*

- **The export start date was outside the current month.** The export used `2026-03-01T00:00:00Z`. A monthly budget must start on the first day of the current month. This file uses `2026-11-01T00:00:00Z`.
- **The export callback output is the wrong address.** `access_endpoint` is not the HTTP trigger URL. `outputs.tf` prints names only.
- **The workspace and the Logic App do not use the export's abbreviations.** The names are `log-cost` and `logic-cost`.
- **`GreaterThan` does not fire on an exact match.** Spend that lands on 50, 100, or 200 does not alert. Verify line 6 passes at or under 50.
- **The budget and the diagnostic setting are subscription scoped.** The nightly script deletes a group tagged `lifetime=1d`. It does not delete these two. `terraform destroy` does, because they are in the configuration.
- **GitHub Actions cannot create the subscription resources.** The planned identity is a Contributor on the resource group. The laptop login creates the budget and the diagnostic setting.
- **Three providers were not registered.** `Microsoft.Insights`, `Microsoft.Logic`, and `Microsoft.OperationalInsights`. `Microsoft.Consumption` printed `Registered` on October 28, 2026. Apply must not register the other three as a side effect. On 26 Nov 2026, `az provider register --wait` on those three printed `Registered` for each, then apply ran with `resource_provider_registrations = "none"`.
- **Init on November 26, 2026.** `terraform init -input=false` configured the `azurerm` backend and printed `Terraform has been successfully initialized!` It installed `hashicorp/azurerm` v5.10.0 and wrote `.terraform.lock.hcl`. `terraform validate` printed `Success! The configuration is valid.`
- **The budget id has to be a path.** The first plan failed with `parsing the Subscription ID: the number of segments didn't match`. The data source returns the id alone. `azurerm_consumption_budget_subscription` in provider 5.10.0 requires `/subscriptions/<id>`. `budget.tf` now builds that path. The id was not printed.
- **Plan on November 26, 2026.** After that fix, `terraform plan -input=false` printed `Plan: 6 to add, 0 to change, 0 to destroy.` The six are the group, the workspace, the action group, the budget, the Logic App, and the diagnostic setting. The email printed as `(sensitive value)`.
- **Apply on November 26, 2026.** `terraform apply -auto-approve -input=false` printed `Apply complete! Resources: 6 added, 0 changed, 0 destroyed.` Names: `rg-cost-poc-zeon01`, `log-cost`, `ag-cost`, `budget-cost-zeon01`, `logic-cost`, `diag-cost-zeon01`. State is the remote blob `cost-dashboard.tfstate`. `az group exists --name rg-cost-poc-zeon01` printed `true`. `./scripts/verify.sh` printed 9 PASS and 1 FAIL. Line 6 failed because Cost Management returned no month-to-date rows. That is not a spend crossing and is not invented as a pass. Verify line 10: `terraform plan` reported no changes.
- **GitHub Plan on pull request 1, 26 Nov 2026.** Run `45925153155` failed in the Plan step. Sign-in with OpenID Connect, format, init, and validate passed. The error text was `No value for required variable` on `alert_email`. There was no `Plan:` line. The subscription budget and the diagnostic setting were not reached, so this run does not show whether the GitHub identity can read them.
- **GitHub Plan rerun, 29 Nov 2026 afternoon.** The reusable plan and apply jobs now pass optional `TF_VAR_alert_email`. The secret is set on this repo. The rerun of `45925153155` still failed in Plan: `403 AuthorizationFailed` reading `rg-cost-poc-zeon01`. The group check that day printed `false`. The Entra app is still there (count 1). This is the group-scoped Contributor limit after a `lifetime=1d` sweep, not an OpenID Connect failure.
- **Keep tag, 29 Nov 2026 evening.** Zeon set `lifetime=keep` so the pipeline group survives the nightly sweep. Laptop apply printed `Apply complete! Resources: 4 added, 0 changed, 0 destroyed.` `az group show --query tags.lifetime` printed `keep`. Pipeline-foundation apply printed `Apply complete! Resources: 1 added, 0 changed, 0 destroyed` (`github_pipeline_contributor`). `./scripts/verify.sh` printed 10 PASS. Tear down is still `terraform destroy`, not the sweep.
- **GitHub Plan after keep, 29 Nov 2026 evening.** Run `46319766705` signed in with OpenID Connect and read `rg-cost-poc-zeon01`. `TF_VAR_alert_email` was present and masked. Plan then failed. Exact text: `401 Unauthorized` reading Scoped Budget `budget-cost-zeon01`, and `403 AuthorizationFailed` on `Microsoft.Insights/diagnosticSettings/read` for `diag-cost-zeon01`. The state lock was released. GitHub Contributor is on the group only. Do not grant subscription-wide rights without a go.
