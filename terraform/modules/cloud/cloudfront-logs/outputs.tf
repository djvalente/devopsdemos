output "s3_bucket_name" {
  description = "S3 bucket storing CloudFront logs"
  value       = aws_s3_bucket.cf_logs.bucket
}

output "glue_database_name" {
  description = "Glue database name for Athena queries"
  value       = aws_glue_catalog_database.cf_logs.name
}

output "glue_table_name" {
  description = "Glue table name for Athena queries"
  value       = aws_glue_catalog_table.cf_logs.name
}

output "athena_workgroup_name" {
  description = "Athena workgroup with enforced output location for CloudFront log queries"
  value       = aws_athena_workgroup.cf_logs.name
}
