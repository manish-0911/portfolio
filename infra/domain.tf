# Custom domain + ACM certificate. Nothing here is created unless var.domain_name is set.
#
# Two ways to validate the certificate:
#
#   Route 53 (route53_zone_name set): validation and the site's alias records are created
#   automatically and the certificate is attached in a single apply.
#
#   External DNS (route53_zone_name empty, e.g. DNS at the registrar or Cloudflare): two phases.
#     1. Apply with certificate_validated = false. The certificate is requested and the
#        `acm_validation_records` output lists the CNAMEs to add at your DNS provider.
#        CloudFront keeps serving on its default *.cloudfront.net certificate meanwhile.
#     2. Once ACM shows the certificate as "Issued", set certificate_validated = true and apply.
#        CloudFront gets the alias and the certificate. Then point domain_name at
#        `cloudfront_domain` with a CNAME at your DNS provider.

locals {
  use_route53 = local.use_domain && var.route53_zone_name != ""
  attach_cert = local.use_domain && (local.use_route53 || var.certificate_validated)
}

resource "aws_acm_certificate" "site" {
  count                     = local.use_domain ? 1 : 0
  provider                  = aws.us_east_1 # CloudFront only accepts us-east-1 certificates
  domain_name               = coalesce(var.certificate_domain, var.domain_name)
  subject_alternative_names = var.certificate_sans
  validation_method         = "DNS"

  lifecycle {
    create_before_destroy = true

    precondition {
      condition = anytrue([
        for n in concat([coalesce(var.certificate_domain, var.domain_name)], var.certificate_sans) :
        n == var.domain_name || (startswith(n, "*.") && trimprefix(var.domain_name, regex("^[^.]+", var.domain_name)) == trimprefix(n, "*"))
      ])
      error_message = "The certificate doesn't cover domain_name. A wildcard matches exactly one label: *.example.com covers a.example.com, not a.b.example.com."
    }
  }
}

# ---------- Route 53 validation (only when a hosted zone is configured) ----------

data "aws_route53_zone" "site" {
  count = local.use_route53 ? 1 : 0
  name  = var.route53_zone_name
}

resource "aws_route53_record" "cert_validation" {
  for_each = local.use_route53 ? {
    for dvo in aws_acm_certificate.site[0].domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      type   = dvo.resource_record_type
      record = dvo.resource_record_value
    }
  } : {}

  zone_id         = data.aws_route53_zone.site[0].zone_id
  name            = each.value.name
  type            = each.value.type
  records         = [each.value.record]
  ttl             = 60
  allow_overwrite = true # example.com and *.example.com share the same validation record
}

resource "aws_route53_record" "site" {
  for_each = local.use_route53 ? toset(["A", "AAAA"]) : toset([])

  zone_id = data.aws_route53_zone.site[0].zone_id
  name    = var.domain_name
  type    = each.key

  alias {
    name                   = aws_cloudfront_distribution.site.domain_name
    zone_id                = aws_cloudfront_distribution.site.hosted_zone_id
    evaluate_target_health = false
  }
}

# ---------- wait for "Issued" before CloudFront uses the certificate ----------

resource "aws_acm_certificate_validation" "site" {
  count           = local.attach_cert ? 1 : 0
  provider        = aws.us_east_1
  certificate_arn = aws_acm_certificate.site[0].arn
  # With external DNS there's nothing to pass: this just waits until ACM has validated the CNAMEs.
  validation_record_fqdns = local.use_route53 ? [for r in aws_route53_record.cert_validation : r.fqdn] : null

  timeouts {
    create = "15m" # fail the run instead of hanging if the DNS records are missing
  }
}
