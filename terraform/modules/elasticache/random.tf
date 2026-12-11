###########################################
## PASSWORD REDIS
###########################################

# Redis does not accept @ " / in AUTH tokens, hence the restricted special set.
resource "random_password" "auth" {
  length           = 32
  special          = true
  override_special = "!&#$^<>-"
}
