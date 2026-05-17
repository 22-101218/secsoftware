# Testing Guide - Verify All Fixes

Run these tests to verify that the security issues have been fixed.

## Setup

1. Start MongoDB:
   ```bash
   C:\Mongo\mongodb-win32-x86_64-windows-8.3.2\bin\mongod.exe --dbpath "C:\Mongo-data"
   ```

2. Start Server:
   ```bash
   cd server
   npm start
   # Or: npm run dev (if installed)
   ```

3. Start Client (in another terminal):
   ```bash
   cd client
   npm run dev
   ```

---

## Test 1: Authorization - Users Can't See Each Other's Messages ✅

**Test**: User A should NOT be able to fetch User B's private messages

1. **Create two accounts**:
   - User A: username=`alice`, email=`alice@test.com`
   - User B: username=`bob`, email=`bob@test.com`

2. **Log in as User A**, send a message to User B

3. **Log in as User B**, try to access User A's messages by:
   - Opening browser DevTools
   - Running in Console:
     ```javascript
     fetch('http://localhost:5000/api/messages/OTHER_USER_ID', {
       headers: { Authorization: 'Bearer ' + localStorage.getItem('token') }
     }).then(r => r.json()).then(d => console.log(d))
     ```

4. **Expected Result**: Should return empty array or only User B's own messages
   - ✅ **PASS**: Only messages with User A are returned
   - ❌ **FAIL**: Messages from ALL users are returned

---

## Test 2: Rate Limiting - Auth Errors Don't Leak to All Endpoints ✅

**Test**: Verify auth rate limiter doesn't affect other endpoints

1. **Spam login attempts** (hit 5+ times rapidly):
   ```bash
   for i in {1..10}; do
     curl -X POST http://localhost:5000/api/auth/login \
       -H "Content-Type: application/json" \
       -d '{"email":"test@test.com","password":"wrongpass"}'
   done
   ```

2. **After rate limit kicks in**, you should see:
   ```json
   { "success": false, "message": "Too many login attempts for this account..." }
   ```

3. **Try a normal API call** (e.g., get users):
   ```bash
   curl -H "Authorization: Bearer YOUR_TOKEN" \
     http://localhost:5000/api/users
   ```

4. **Expected Result**: 
   - ✅ **PASS**: Users endpoint works fine, shows different error message
   - ❌ **FAIL**: Gets the "Too many login attempts" message

---

## Test 3: Socket.IO - Can't Join Unauthorized Groups ✅

**Test**: User should NOT be able to join a group they're not in

1. **Create Group with User A** (group only has Alice)

2. **Log in as User B** (Bob is NOT in the group)

3. **Open DevTools Console** and run:
   ```javascript
   // Try to join the group
   const socket = io('http://localhost:5000', {
     auth: { token: localStorage.getItem('token') }
   });
   socket.emit('join-group', 'GROUP_ID_HERE');
   
   // Listen for group messages
   socket.on('receive-message', (msg) => {
     console.log('Got message:', msg); // Should NOT appear
   });
   
   // Wait 5 seconds and check console
   ```

4. **Meanwhile, have User A send a message** to the group

5. **Expected Result**:
   - ✅ **PASS**: User B receives NO group messages
   - ❌ **FAIL**: User B receives the message from the group

---

## Test 4: Pagination - Can Access Older Messages ✅

**Test**: Verify pagination works for messages

1. **Create 150+ messages** between User A and User B
   - Can use a script or send manually

2. **Fetch first batch** (should be limited to 100):
   ```bash
   curl -H "Authorization: Bearer TOKEN" \
     "http://localhost:5000/api/messages/USERID?skip=0&limit=50"
   ```

3. **Fetch second batch**:
   ```bash
   curl -H "Authorization: Bearer TOKEN" \
     "http://localhost:5000/api/messages/USERID?skip=50&limit=50"
   ```

4. **Check response includes pagination info**:
   ```json
   {
     "success": true,
     "messages": [...],
     "total": 150,
     "skip": 0,
     "limit": 50
   }
   ```

5. **Expected Result**:
   - ✅ **PASS**: Can fetch all messages in batches using skip/limit
   - ❌ **FAIL**: Only first 100 messages available, can't get older ones

---

## Test 5: Group Member Leave ✅

**Test**: User can leave a group

1. **Create group with User A, B, C** (all as members)

2. **Log in as User C**

3. **Send DELETE request to leave group**:
   ```bash
   curl -X DELETE \
     -H "Authorization: Bearer TOKEN" \
     "http://localhost:5000/api/groups/GROUP_ID/members/USER_C_ID"
   ```

4. **Expected Response**:
   ```json
   { "success": true, "message": "Member removed from group" }
   ```

5. **Verify User C can't see group anymore**:
   - Refresh page
   - Group should not appear in list

6. **Expected Result**:
   - ✅ **PASS**: User C successfully leaves group and can't see it
   - ❌ **FAIL**: User C still in group or can still see messages

---

## Test 6: Message Rate Limiting ✅

**Test**: Can't spam more than 50 messages per minute

1. **Send 60 messages as fast as possible**:
   ```javascript
   for (let i = 0; i < 60; i++) {
     fetch('http://localhost:5000/api/messages', {
       method: 'POST',
       headers: {
         Authorization: 'Bearer ' + localStorage.getItem('token'),
         'Content-Type': 'application/json'
       },
       body: JSON.stringify({
         content: 'Test ' + i,
         receiverId: 'OTHER_USER_ID',
         nonce: 'nonce-' + i,
         timestamp: Date.now()
       })
     });
   }
   ```

2. **Around message #50**, you should get:
   ```json
   { "success": false, "message": "Too many messages sent..." }
   ```

3. **Expected Result**:
   - ✅ **PASS**: Rate limited after 50 messages
   - ❌ **FAIL**: Can send unlimited messages

---

## Test 7: Invalid ObjectIds Rejected ✅

**Test**: Sending malformed IDs should return 400 error

```bash
# Try to fetch with invalid user ID
curl -H "Authorization: Bearer TOKEN" \
  "http://localhost:5000/api/messages/invalid-id-format"
```

**Expected Response**:
```json
{ "success": false, "message": "Invalid user ID" }
```

- ✅ **PASS**: Returns 400 with clear error message
- ❌ **FAIL**: Returns 500 or crashes

---

## Test 8: Environment Variables ✅

**Test**: Server validates required environment variables on startup

1. **Temporarily comment out variables in .env**
2. **Try to start server**:
   ```bash
   npm start
   ```

**Expected Output**:
```
❌ Missing required environment variables: JWT_SECRET, ENCRYPTION_KEY
```

Then server exits with code 1.

- ✅ **PASS**: Clear error message and exits gracefully
- ❌ **FAIL**: Server starts with missing variables

---

## Test 9: HTTPS Validation in Production ✅

**Test**: Client warns if API URL isn't HTTPS in production

This only shows in production build. In development it's silent.

```bash
cd client
npm run build
npm run preview
```

**Check DevTools Console** - should see warning if API_URL doesn't use HTTPS.

---

## Test 10: Socket Reconnection Limit ✅

**Test**: Socket won't infinitely reconnect

1. **Start server**
2. **Connect from client**
3. **Stop MongoDB** (or server)
4. **Watch DevTools Console**
5. **Wait for reconnection attempts**

**Expected**:
- Attempts show "Reconnection attempt 1/10", "2/10", etc.
- After 10 attempts, it stops trying
- Doesn't say "Infinity" or keep trying forever

- ✅ **PASS**: Limited to 10 attempts
- ❌ **FAIL**: Keeps trying forever

---

## Quick Test Checklist

Print this and check each box as you complete tests:

```
[ ] Test 1: Users can't see each other's messages
[ ] Test 2: Auth rate limiter isolated to /api/auth
[ ] Test 3: Can't join unauthorized groups
[ ] Test 4: Pagination works for messages
[ ] Test 5: Can leave groups
[ ] Test 6: Message rate limiting works
[ ] Test 7: Invalid ObjectIds return 400
[ ] Test 8: Server validates required env vars
[ ] Test 9: HTTPS validation in production
[ ] Test 10: Socket reconnection limited to 10x
```

---

## Troubleshooting

### "Cannot GET /api/messages/..."
- **Problem**: Server not running
- **Solution**: Check server is started with `npm start`

### "Invalid user ID" error
- **Problem**: Using wrong ID format
- **Solution**: Copy ID from MongoDB, ensure it's valid ObjectId

### Rate limiting not working
- **Problem**: Limiter key not matching user
- **Solution**: Check `req.user.id` is set properly in auth middleware

### Socket not connecting
- **Problem**: Token expired or invalid
- **Solution**: Log out and log back in to get fresh token

---

## Expected Results Summary

| Test | Before Fixes | After Fixes |
|------|-------------|------------|
| See other users' messages | ❌ Yes (FAIL) | ✅ No (PASS) |
| Auth errors leak to /api/users | ❌ Yes (FAIL) | ✅ No (PASS) |
| Join groups without permission | ❌ Yes (FAIL) | ✅ No (PASS) |
| Access 100+ old messages | ❌ No (FAIL) | ✅ Yes (PASS) |
| Leave groups | ❌ No (FAIL) | ✅ Yes (PASS) |
| Message rate limiting | ❌ No (FAIL) | ✅ Yes (PASS) |
| ObjectId validation | ❌ No (FAIL) | ✅ Yes (PASS) |
| Env var validation | ❌ No (FAIL) | ✅ Yes (PASS) |

---

**All tests passing? You're good to deploy! 🚀**

If any tests fail, check the console logs in both server and browser DevTools for error messages.
