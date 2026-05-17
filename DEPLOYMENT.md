# Deployment Guide

Follow these steps to safely deploy the fixed codebase.

## Pre-Deployment Checklist

### 1. Remove Secrets from Git History ⚠️ CRITICAL

```bash
cd secsoftware

# Remove .env from git tracking (but keep the file locally)
git rm --cached server/.env

# Verify it's removed from tracking
git status
# Should show: deleted: server/.env (not in git anymore)

# Commit the change
git commit -m "Remove .env from version control"

# Optional: Clean up old commits that have .env
# (only if .env was committed before)
git filter-branch --tree-filter 'rm -f server/.env' -- --all
git push origin --force-all
```

### 2. Verify .gitignore is Correct

```bash
# Confirm .env is listed in .gitignore
cat server/.gitignore | grep .env
```

Should output:
```
.env
.env.local
.env.*.local
```

### 3. Test Locally First

```bash
# Start MongoDB
C:\Mongo\mongodb-win32-x86_64-windows-8.3.2\bin\mongod.exe --dbpath "C:\Mongo-data"

# Install dependencies (server)
cd server
npm install

# Install dependencies (client)
cd ../client
npm install

# Run tests (see TESTING_GUIDE.md)
# ... run all 10 tests ...

# All tests passing?
# ✅ Good to proceed
```

## Staging Deployment

### Step 1: Set Up Environment Variables

Create a `.env` file with REAL values (NOT development values):

```bash
# staging/.env (do NOT commit this file)
MONGODB_URI=mongodb+srv://staginguser:PASSWORD@cluster.mongodb.net/secsoftware-staging?retryWrites=true&w=majority

JWT_SECRET=$(node -e "console.log(require('crypto').randomBytes(32).toString('hex'))")
# Copy the output and paste it here
JWT_SECRET=your-32-char-random-key-here...

ENCRYPTION_KEY=$(node -e "console.log(require('crypto').randomBytes(32).toString('hex'))")
# Copy the output and paste it here
ENCRYPTION_KEY=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef

CLIENT_URL=https://staging-frontend.example.com
PORT=5000
NODE_ENV=staging
```

### Step 2: Deploy Server to Hosting

**Option A: Heroku**
```bash
heroku login
heroku create secsoftware-staging-api
git push heroku main

# Set environment variables
heroku config:set JWT_SECRET="..."
heroku config:set ENCRYPTION_KEY="..."
heroku config:set MONGODB_URI="..."
heroku config:set CLIENT_URL="..."

# View logs
heroku logs --tail
```

**Option B: Vercel/Railway/Render** - Follow their docs, then set env vars in dashboard

### Step 3: Deploy Client to Hosting

Create `.env.production`:
```bash
VITE_API_URL=https://staging-api.example.com/api
```

**Option A: Vercel**
```bash
npm run build
vercel --prod
```

**Option B: Netlify**
```bash
npm run build
netlify deploy --prod --dir=dist
```

### Step 4: Test Staging Environment

Run all tests from TESTING_GUIDE.md against staging URLs:
- Replace `http://localhost:5000` with `https://staging-api.example.com`
- Replace `http://localhost:5173` with `https://staging-frontend.example.com`

```bash
# Test authorization (staging)
curl -H "Authorization: Bearer TOKEN" \
  https://staging-api.example.com/api/messages/OTHERUSERID
```

Verify:
- ✅ All tests pass
- ✅ No console errors
- ✅ No security warnings
- ✅ Response times acceptable
- ✅ Database connection working

### Step 5: Security Audit

- [ ] Run [OWASP ZAP](https://www.zaproxy.org/) security scan
- [ ] Check SSL certificate is valid
- [ ] Verify HTTPS enforcement
- [ ] Check all security headers with: `https://securityheaders.com`
- [ ] Expected headers:
  - ✅ Strict-Transport-Security
  - ✅ X-Content-Type-Options
  - ✅ X-Frame-Options
  - ✅ Content-Security-Policy

## Production Deployment

### Step 1: Generate New Secret Keys

**NEVER reuse staging keys in production!**

```bash
# Generate new JWT_SECRET
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"

# Generate new ENCRYPTION_KEY
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"

# Store these securely:
# - Password manager (LastPass, 1Password, Bitwarden)
# - Secrets management service (AWS Secrets Manager, Vault)
# - NOT in git, NOT in slack, NOT in email
```

### Step 2: Set Up Production Database

**MongoDB Atlas**:
1. Create a new cluster (different from staging)
2. Enable IP whitelist for your production servers
3. Create a database user
4. Copy connection string
5. Format: `mongodb+srv://user:pass@cluster.mongodb.net/secsoftware?retryWrites=true&w=majority`

### Step 3: Configure Production Environment

```bash
# production/.env (NOT committed, kept in secrets manager)
MONGODB_URI=mongodb+srv://produser:PASSWORD@prod-cluster.mongodb.net/secsoftware?retryWrites=true&w=majority

JWT_SECRET=your-NEW-32-char-key-from-step-1...
ENCRYPTION_KEY=your-NEW-64-hex-key-from-step-1...

CLIENT_URL=https://frontend.example.com
PORT=5000
NODE_ENV=production
```

### Step 4: Enable Backups

**MongoDB Backups**:
- Enable automated daily backups in MongoDB Atlas
- Configure Point-in-Time Recovery (PITR)
- Test restore procedure

**Application Backups**:
- Back up all environment variables to secrets manager
- Document the deployment configuration
- Keep deployment procedure documented

### Step 5: Deploy to Production

**Same as staging, but with production URLs and keys**

```bash
# Server deployment
git push production main  # or heroku/vercel/railway

# Client deployment  
npm run build
# Deploy dist/ to hosting

# Set production env vars in hosting platform dashboard
```

### Step 6: Final Testing

**Full Production Test Cycle**:
1. Run all 10 tests from TESTING_GUIDE.md
2. Monitor error logs for 24 hours
3. Monitor database performance
4. Check backup jobs ran successfully

### Step 7: Setup Monitoring & Alerting

```bash
# Option 1: Simple - Use Hosting Platform's Built-in
# - Heroku Shields
# - Vercel Analytics
# - Railway Alerts

# Option 2: Advanced - Add Monitoring Service
# - Datadog
# - New Relic
# - Sentry (for error tracking)
```

### Step 8: Document for Operations Team

Create runbook with:
- [ ] How to restart server
- [ ] How to view logs
- [ ] How to rollback to previous version
- [ ] How to access database
- [ ] How to rotate secrets
- [ ] Emergency contact info

## Post-Deployment

### Week 1: Monitor Closely

- [ ] Check error logs daily
- [ ] Monitor database performance
- [ ] Verify backups running
- [ ] Monitor uptime
- [ ] Check for security issues

### Month 1: Security Review

- [ ] Run OWASP ZAP scan again
- [ ] Check security headers
- [ ] Review access logs for anomalies
- [ ] Verify JWT tokens expiring correctly
- [ ] Check encryption working end-to-end

### Ongoing: Maintenance Schedule

**Weekly**:
- Check error logs
- Monitor uptime
- Verify backups

**Monthly**:
- Security headers audit
- Database performance review
- Update dependencies (if needed)

**Quarterly**:
- Full security audit
- Performance testing
- Disaster recovery drill

**Annually**:
- Key rotation (JWT_SECRET, ENCRYPTION_KEY)
- Security penetration testing
- Compliance audit

## Rollback Procedure (If Needed)

If something goes wrong in production:

```bash
# 1. Stop deployment
heroku maintenance:on  # or equivalent

# 2. Identify the issue
# Check logs to understand what broke

# 3. Rollback to previous version
git revert HEAD
git push production main

# 4. Restart services
heroku maintenance:off
heroku restart

# 5. Verify rollback worked
# Run tests again
# Monitor logs
```

## Environment Variables Reference

### Required (Always)
```
MONGODB_URI=...      # MongoDB connection string
JWT_SECRET=...       # Min 32 chars, use crypto.randomBytes(32)
ENCRYPTION_KEY=...   # Exactly 64 hex chars, use crypto.randomBytes(32)
```

### Required (Unless using defaults)
```
CLIENT_URL=...       # Frontend domain (default: http://localhost:5173)
PORT=...             # Server port (default: 5000)
```

### Optional
```
NODE_ENV=...         # development/staging/production (default: development)
```

## Security Checklist Before Going Live

- [ ] JWT_SECRET changed from development
- [ ] ENCRYPTION_KEY changed from development  
- [ ] .env removed from git
- [ ] .gitignore contains .env
- [ ] SSL/HTTPS enabled
- [ ] HSTS header enabled (max-age: 31536000)
- [ ] CSP header configured
- [ ] CORS origin set to specific domain (NOT *)
- [ ] Database backups automated
- [ ] Monitoring/alerting configured
- [ ] Error logging enabled
- [ ] Rate limiting working
- [ ] All 10 tests passing
- [ ] Security headers verified

---

## Troubleshooting Deployment

### "Cannot connect to database"
```
Solution: Verify MONGODB_URI is correct
- Check IP whitelist (if using MongoDB Atlas)
- Verify username/password
- Check database name in URL
```

### "Invalid JWT_SECRET"
```
Solution: JWT_SECRET must be >= 32 characters
- Generate new one: node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
```

### "Invalid ENCRYPTION_KEY"
```
Solution: ENCRYPTION_KEY must be exactly 64 hex characters (32 bytes)
- Generate new one: node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
```

### "CORS errors"
```
Solution: CLIENT_URL doesn't match frontend domain
- In staging: should be https://staging-frontend.example.com
- In production: should be https://frontend.example.com
- Remove localhost references in production
```

### "Tests failing after deployment"
```
Solution: Check environment variables
- Verify all env vars set correctly
- Check for typos in URLs
- Verify JWT_SECRET/ENCRYPTION_KEY not corrupted
- Check database has data (not empty)
```

---

**Ready to deploy? Follow the steps above and you'll have a production-ready, secure application! 🚀**
