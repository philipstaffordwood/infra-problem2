variable "aws_region" {
  description = "AWS region to deploy infrastructure"
  type        = string
  default     = "us-east-1"
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.medium"
}

variable "key_name" {
  description = "Name of an existing EC2 key pair for SSH access"
  type        = string
}

variable "allowed_ssh_cidr" {
  description = "CIDR block allowed to SSH into the instance (your IP/32)"
  type        = string
  default     = "0.0.0.0/0"
}

variable "project_name" {
  description = "Project name used for tagging resources"
  type        = string
  default     = "newsfeed"
}
