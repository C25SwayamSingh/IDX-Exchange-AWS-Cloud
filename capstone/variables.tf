variable "name" {
  description = "Prefix for every resource name"
  type        = string
  default     = "propertylite"
}

variable "region" {
  description = "us-east-2 is the only region this account's organization allows"
  type        = string
  default     = "us-east-2"
}

variable "alert_email" {
  description = "Where CloudWatch alarm notifications are sent"
  type        = string
  default     = "swayamsingh.connect@gmail.com"
}

variable "desired_count" {
  description = "Number of Fargate tasks; 2 so there is one in each Availability Zone"
  type        = number
  default     = 2
}
