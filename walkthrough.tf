# A second empty Logic App in the cost group.
# The pull-request job plans this. It does not apply. Merge to
# main is what would create it. Contributor on rg-cost-poc-zeon01
# can add this app. It cannot add a subscription budget.
#
# walkthrough is the role. logic-cost is the real container.
# The HTTP trigger stays off this app.

resource "azurerm_logic_app_workflow" "walkthrough" {
  name                = var.walkthrough_logic_app_name
  location            = var.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags

  lifecycle {
    ignore_changes = [tags["created"]]
  }
}
