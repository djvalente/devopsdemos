# ============================================================
# S3 Bucket for CloudFront logs
# ============================================================

resource "aws_s3_bucket" "cf_logs" {
  bucket_prefix = "cf-logs-"
  force_destroy = true
  tags          = { Name = "cloudfront-logs" }
}

# ============================================================
# IAM Role for Firehose
# ============================================================

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

resource "aws_iam_role" "firehose" {
  name_prefix = "cf-firehose-"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "firehose.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "firehose_s3" {
  name_prefix = "firehose-s3-"
  role        = aws_iam_role.firehose.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "s3:AbortMultipartUpload",
        "s3:GetBucketLocation",
        "s3:GetObject",
        "s3:ListBucket",
        "s3:ListBucketMultipartUploads",
        "s3:PutObject"
      ]
      Resource = [
        aws_s3_bucket.cf_logs.arn,
        "${aws_s3_bucket.cf_logs.arn}/*"
      ]
    }]
  })
}

# ============================================================
# Firehose Delivery Stream -> S3
# ============================================================

resource "aws_kinesis_firehose_delivery_stream" "cf_logs" {
  name        = "cf-logs-stream"
  destination = "extended_s3"

  extended_s3_configuration {
    role_arn            = aws_iam_role.firehose.arn
    bucket_arn          = aws_s3_bucket.cf_logs.arn
    prefix              = "logs/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/hour=!{timestamp:HH}/"
    error_output_prefix = "errors/!{firehose:error-output-type}/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/"

    buffering_size     = 1
    buffering_interval = 60
  }

  tags = {
    LogDeliveryEnabled = "true"
  }
}

# ============================================================
# CloudWatch Vended Logs: CloudFront -> Firehose
# ============================================================

resource "aws_cloudwatch_log_delivery_source" "cf" {
  name         = "cf-standard-logs"
  log_type     = "ACCESS_LOGS"
  resource_arn = var.distribution_arn
}

resource "aws_cloudwatch_log_delivery_destination" "firehose" {
  name          = "cf-logs-firehose"
  output_format = "json"

  delivery_destination_configuration {
    destination_resource_arn = aws_kinesis_firehose_delivery_stream.cf_logs.arn
  }
}

resource "aws_cloudwatch_log_delivery" "cf_to_firehose" {
  delivery_source_name     = aws_cloudwatch_log_delivery_source.cf.name
  delivery_destination_arn = aws_cloudwatch_log_delivery_destination.firehose.arn
}

# ============================================================
# Glue Database + Table for Athena
# ============================================================

resource "aws_athena_workgroup" "cf_logs" {
  name          = "devops-agent-demo"
  force_destroy = true

  configuration {
    enforce_workgroup_configuration = true

    result_configuration {
      output_location = "s3://${aws_s3_bucket.cf_logs.bucket}/athena-results/"
    }
  }

  tags = { Name = "devops-agent-demo" }
}

resource "aws_glue_catalog_database" "cf_logs" {
  name = "cloudfront_logs"

  create_table_default_permission {
    permissions = ["ALL"]
    principal {
      data_lake_principal_identifier = "IAM_ALLOWED_PRINCIPALS"
    }
  }
}

# Grant IAM-based access to the database (Lake Formation)
resource "aws_lakeformation_permissions" "cf_logs_db" {
  principal = "IAM_ALLOWED_PRINCIPALS"

  permissions = ["ALL"]

  database {
    name = aws_glue_catalog_database.cf_logs.name
  }
}

# Grant IAM-based access to the access_logs table
resource "aws_lakeformation_permissions" "cf_logs_tables" {
  principal = "IAM_ALLOWED_PRINCIPALS"

  permissions = ["ALL"]

  table {
    database_name = aws_glue_catalog_database.cf_logs.name
    name          = aws_glue_catalog_table.cf_logs.name
  }
}

resource "aws_glue_catalog_table" "cf_logs" {
  database_name = aws_glue_catalog_database.cf_logs.name
  name          = "access_logs"
  table_type    = "EXTERNAL_TABLE"

  parameters = {
    EXTERNAL                    = "TRUE"
    "projection.enabled"        = "true"
    "projection.year.type"      = "integer"
    "projection.year.range"     = "2025,2030"
    "projection.month.type"     = "integer"
    "projection.month.range"    = "01,12"
    "projection.month.digits"   = "2"
    "projection.day.type"       = "integer"
    "projection.day.range"      = "01,31"
    "projection.day.digits"     = "2"
    "projection.hour.type"      = "integer"
    "projection.hour.range"     = "00,23"
    "projection.hour.digits"    = "2"
    "storage.location.template" = "s3://${aws_s3_bucket.cf_logs.bucket}/logs/year=$${year}/month=$${month}/day=$${day}/hour=$${hour}/"
  }

  partition_keys {
    name = "year"
    type = "int"
  }
  partition_keys {
    name = "month"
    type = "int"
  }
  partition_keys {
    name = "day"
    type = "int"
  }
  partition_keys {
    name = "hour"
    type = "int"
  }

  storage_descriptor {
    location      = "s3://${aws_s3_bucket.cf_logs.bucket}/logs/"
    input_format  = "org.apache.hadoop.mapred.TextInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat"

    ser_de_info {
      serialization_library = "org.openx.data.jsonserde.JsonSerDe"
      parameters = {
        "paths" = "c-ip,c-port,cs(Cookie),cs(Host),cs(Referer),cs(User-Agent),cs-bytes,cs-method,cs-protocol,cs-protocol-version,cs-uri-query,cs-uri-stem,date,fle-encrypted-fields,fle-status,sc-bytes,sc-content-len,sc-content-type,sc-range-end,sc-range-start,sc-status,ssl-cipher,ssl-protocol,time,time-taken,time-to-first-byte,x-edge-detailed-result-type,x-edge-location,x-edge-request-id,x-edge-response-result-type,x-edge-result-type,x-forwarded-for,x-host-header"
      }
    }

    columns {
      name = "date"
      type = "string"
    }
    columns {
      name = "time"
      type = "string"
    }
    columns {
      name = "x-edge-location"
      type = "string"
    }
    columns {
      name = "sc-bytes"
      type = "string"
    }
    columns {
      name = "c-ip"
      type = "string"
    }
    columns {
      name = "cs-method"
      type = "string"
    }
    columns {
      name = "cs(host)"
      type = "string"
    }
    columns {
      name = "cs-uri-stem"
      type = "string"
    }
    columns {
      name = "sc-status"
      type = "string"
    }
    columns {
      name = "cs(referer)"
      type = "string"
    }
    columns {
      name = "cs(user-agent)"
      type = "string"
    }
    columns {
      name = "cs-uri-query"
      type = "string"
    }
    columns {
      name = "cs(cookie)"
      type = "string"
    }
    columns {
      name = "x-edge-result-type"
      type = "string"
    }
    columns {
      name = "x-edge-request-id"
      type = "string"
    }
    columns {
      name = "x-host-header"
      type = "string"
    }
    columns {
      name = "cs-protocol"
      type = "string"
    }
    columns {
      name = "cs-bytes"
      type = "string"
    }
    columns {
      name = "time-taken"
      type = "string"
    }
    columns {
      name = "x-forwarded-for"
      type = "string"
    }
    columns {
      name = "ssl-protocol"
      type = "string"
    }
    columns {
      name = "ssl-cipher"
      type = "string"
    }
    columns {
      name = "x-edge-response-result-type"
      type = "string"
    }
    columns {
      name = "cs-protocol-version"
      type = "string"
    }
    columns {
      name = "fle-status"
      type = "string"
    }
    columns {
      name = "fle-encrypted-fields"
      type = "string"
    }
    columns {
      name = "c-port"
      type = "string"
    }
    columns {
      name = "time-to-first-byte"
      type = "string"
    }
    columns {
      name = "x-edge-detailed-result-type"
      type = "string"
    }
    columns {
      name = "sc-content-type"
      type = "string"
    }
    columns {
      name = "sc-content-len"
      type = "string"
    }
    columns {
      name = "sc-range-start"
      type = "string"
    }
    columns {
      name = "sc-range-end"
      type = "string"
    }
  }
}
