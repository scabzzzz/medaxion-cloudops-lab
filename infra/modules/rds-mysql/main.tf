resource "aws_db_subnet_group" "this" {
  name       = var.name
  subnet_ids = var.data_subnet_ids
}

resource "aws_security_group" "db" {
  name        = "${var.name}-db"
  description = "MySQL from the app tasks only"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.name}-db" }
}

resource "aws_vpc_security_group_ingress_rule" "from_app" {
  security_group_id            = aws_security_group.db.id
  description                  = "MySQL from ECS tasks"
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  referenced_security_group_id = var.app_security_group_id
}
# No egress rules: the DB never initiates connections.

resource "aws_db_parameter_group" "this" {
  name   = var.name
  family = var.parameter_group_family

  # Server refuses any connection that isn't TLS (HIPAA: encryption in transit).
  parameter {
    name  = "require_secure_transport"
    value = "1"
  }

  # Feed the slow query log (exported to CloudWatch below).
  parameter {
    name  = "slow_query_log"
    value = "1"
  }

  parameter {
    name  = "long_query_time"
    value = "2"
  }
}

resource "aws_db_instance" "this" {
  identifier     = var.name
  engine         = "mysql"
  engine_version = var.engine_version
  instance_class = var.instance_class

  db_name  = var.db_name
  username = var.master_username
  # RDS generates the password, stores it in Secrets Manager (encrypted) and
  # can rotate it. It never appears in Terraform code, plans or state.
  manage_master_user_password = true

  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage
  storage_type          = "gp3"
  storage_encrypted     = true # KMS at rest (AWS-managed key)

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.db.id]
  parameter_group_name   = aws_db_parameter_group.this.name
  publicly_accessible    = false
  multi_az               = var.multi_az
  ca_cert_identifier     = "rds-ca-rsa2048-g1"

  backup_retention_period = var.backup_retention_days
  copy_tags_to_snapshot   = true
  # With a partial version ("8.4"), RDS keeps the instance on the latest 8.4.x.
  auto_minor_version_upgrade = true

  enabled_cloudwatch_logs_exports = ["error", "slowquery"]

  deletion_protection = var.deletion_protection
  skip_final_snapshot = var.skip_final_snapshot
  # Final snapshot name is only used when skip_final_snapshot = false.
  final_snapshot_identifier = "${var.name}-final"

  # dev: apply changes now instead of waiting for the maintenance window.
  apply_immediately = true
}
