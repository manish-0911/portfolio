locals {
  use_domain   = var.domain_name != ""
  s3_origin_id = "s3-site"
  api_origin   = "api-gateway"
  api_domain   = replace(aws_apigatewayv2_api.visits.api_endpoint, "https://", "")
}

# AWS managed policies (stable IDs, documented by AWS)
locals {
  cache_policy_optimized     = "658327ea-f89d-4fab-a63d-7e88639e58f6" # CachingOptimized
  cache_policy_disabled      = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad" # CachingDisabled
  origin_req_all_except_host = "b689b0a8-53d0-40ab-baf2-68738e2966ac" # AllViewerExceptHostHeader
  response_headers_security  = "67f7725c-6f97-4210-82d7-5512b31e9d03" # SecurityHeadersPolicy
}

resource "aws_cloudfront_origin_access_control" "site" {
  name                              = "${var.project_name}-oac"
  description                       = "CloudFront access to the private site bucket"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# Sends every hostname except domain_name to https://domain_name with a 301, keeping the path and
# query string. One canonical address keeps search results, link previews and GoatCounter on one site.
# Created only once the certificate (and so the extra aliases) is attached.
resource "aws_cloudfront_function" "redirect_to_primary" {
  count   = local.attach_cert && length(local.redirect_domains) > 0 ? 1 : 0
  name    = "${var.project_name}-redirect-to-primary"
  runtime = "cloudfront-js-2.0"
  comment = "301 from redirect_domains to ${var.domain_name}"
  publish = true
  code    = <<-EOT
    var PRIMARY = ${jsonencode(var.domain_name)};

    function handler(event) {
      var request = event.request;
      var host = (request.headers.host && request.headers.host.value || '').toLowerCase();
      if (host === PRIMARY) return request;

      var parts = [];
      var qs = request.querystring;
      for (var key in qs) {
        var values = qs[key].multiValue ? qs[key].multiValue : [qs[key]];
        for (var i = 0; i < values.length; i++) {
          parts.push(values[i].value === '' ? key : key + '=' + values[i].value);
        }
      }

      return {
        statusCode: 301,
        statusDescription: 'Moved Permanently',
        headers: {
          location: { value: 'https://' + PRIMARY + request.uri + (parts.length ? '?' + parts.join('&') : '') },
          'cache-control': { value: 'max-age=3600' }
        }
      };
    }
  EOT
}

resource "aws_cloudfront_distribution" "site" {
  enabled             = true
  is_ipv6_enabled     = true
  http_version        = "http2and3"
  comment             = "${var.project_name} static site + API"
  default_root_object = "index.html"
  price_class         = "PriceClass_200" # includes India edge locations
  aliases             = local.attach_cert ? local.served_domains : []

  # Origin 1: static files in S3
  origin {
    origin_id                = local.s3_origin_id
    domain_name              = aws_s3_bucket.site.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.site.id
  }

  # Origin 2: visitor-counter API (served from the same domain, so no CORS needed)
  origin {
    origin_id   = local.api_origin
    domain_name = local.api_domain

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  default_cache_behavior {
    target_origin_id           = local.s3_origin_id
    viewer_protocol_policy     = "redirect-to-https"
    allowed_methods            = ["GET", "HEAD"]
    cached_methods             = ["GET", "HEAD"]
    compress                   = true
    cache_policy_id            = local.cache_policy_optimized
    response_headers_policy_id = local.response_headers_security

    dynamic "function_association" {
      for_each = aws_cloudfront_function.redirect_to_primary
      content {
        event_type   = "viewer-request"
        function_arn = function_association.value.arn
      }
    }
  }

  ordered_cache_behavior {
    path_pattern               = "/api/*"
    target_origin_id           = local.api_origin
    viewer_protocol_policy     = "https-only"
    allowed_methods            = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods             = ["GET", "HEAD"]
    compress                   = true
    cache_policy_id            = local.cache_policy_disabled
    origin_request_policy_id   = local.origin_req_all_except_host
    response_headers_policy_id = local.response_headers_security
  }

  # With OAC and no s3:ListBucket, a missing file returns 403. Show a real 404 page instead.
  custom_error_response {
    error_code            = 403
    response_code         = 404
    response_page_path    = "/404.html"
    error_caching_min_ttl = 60
  }

  custom_error_response {
    error_code            = 404
    response_code         = 404
    response_page_path    = "/404.html"
    error_caching_min_ttl = 60
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = !local.attach_cert
    acm_certificate_arn            = local.attach_cert ? aws_acm_certificate_validation.site[0].certificate_arn : null
    ssl_support_method             = local.attach_cert ? "sni-only" : null
    minimum_protocol_version       = local.attach_cert ? "TLSv1.2_2021" : "TLSv1"
  }
}
