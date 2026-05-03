# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**br-videoToMD** is an AWS serverless pipeline that converts video files to structured Markdown documents.

**Pipeline flow:**
```
S3 Upload → Step Functions → Amazon Transcribe → Bedrock (Claude) → Markdown Output
```

## Architecture

### AWS Services
- **S3**: Video input bucket, transcription output, markdown output
- **Step Functions**: Pipeline orchestration with state machine
- **Amazon Transcribe**: Audio-to-text conversion with speaker diarization
- **Bedrock**: Claude models for content structuring and Markdown generation
- **Lambda**: Python 3.12 functions for each pipeline step

### Pipeline Steps
1. Video uploaded to S3 triggers Step Functions via EventBridge
2. Lambda starts Transcribe job (async)
3. Step Functions waits/polls for job completion
4. Lambda retrieves transcript, invokes Bedrock to structure content
5. Final Markdown document saved to output S3 bucket

## AWS Configuration

- **Region**: us-east-1
- **Account**: 590184138110
- **Bedrock Models**: Claude 3.5 Sonnet (primary), Claude 3 Haiku (economical)
- **Transcribe**: Spanish (es-US) with auto-detect, speaker labels enabled

## Development Commands

```bash
# Deploy infrastructure (when Terraform is set up)
terraform -chdir=terraform init
terraform -chdir=terraform plan
terraform -chdir=terraform apply

# Test Lambda locally
python -m pytest tests/

# Package Lambda
cd lambda && zip -r function.zip .
```

## Project Structure (Planned)

```
terraform/           # IaC modules (S3, Lambda, Step Functions)
lambda/              # Python Lambda functions
  start_transcribe/
  check_transcribe/
  process_bedrock/
  generate_markdown/
tests/               # Unit tests
```

## Custom Agents

This project includes specialized Claude Code agents in `.claude/agents/`:
- **bedrock-architect**: Transcribe/Bedrock integration, prompt design
- **cloud-architect**: Step Functions, S3, Lambda, Terraform infrastructure
