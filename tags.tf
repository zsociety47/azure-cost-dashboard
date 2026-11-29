# Tags the nightly delete script reads.
# variables.tf holds project, environment, managed-by, and owner.
# This file adds the two tags that file cannot hold.
#
# lifetime = keep: envctl.sh only deletes groups tagged lifetime=1d.
# This group holds GitHub Contributor for the shared pipeline, so a 1d
# sweep would remove the group and the assignment and GitHub Plan would 403.
# created is the UTC time of the first apply. timestamp() changes on every
# plan, so the resource that uses these tags must ignore changes to created.
# The budget and the diagnostic setting do not accept tags.

locals {
  created = formatdate("YYYY-MM-DD'T'hh:mm:ss'Z'", timestamp())

  tags = merge(var.tags, {
    lifetime = "keep"
    created  = local.created
  })
}
