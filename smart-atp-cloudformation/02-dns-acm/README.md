# Module 2: DNS & ACM Certificate - Quick Reference

## 📁 Files

- `certificate.yaml` - CloudFormation template
- `dns-records.yaml` - DNS A records (deploy after load balancers)
- `DEPLOY.md` - Complete deployment guide
- `deploy-module-02.ps1` - Automated deployment script

## 🚀 Quick Deploy

### Option 1: Automated Script (Easiest)

```powershell
.\deploy-module-02.ps1 -DomainName "gujaratyoga.com"
```

### Option 2: Manual Commands

```powershell
# Deploy
aws cloudformation create-stack `
  --stack-name smart-atp-gujaratyoga-dns `
  --template-body file://02-dns-acm/certificate.yaml `
  --parameters ParameterKey=DomainName,ParameterValue=gujaratyoga.com `
  --region us-east-1

# Wait
aws cloudformation wait stack-create-complete --stack-name smart-atp-gujaratyoga-dns

# Verify
bash ../check-module-deployment.sh gujaratyoga
```

## ✅ What Gets Created

- Route53 Hosted Zone
- ACM SSL Certificate (wildcard: `*.gujaratyoga.com`)
- DNS validation records (automatic)

## ⏱️ Timeline

- Stack creation: 2-3 min
- Certificate validation: 5-30 min (after nameserver update)

## 📝 Note

Since `gujaratyoga.com` is registered in Route53, nameservers should auto-update. If not, see `DEPLOY.md` for manual update steps.

---

For complete instructions, see `DEPLOY.md`
