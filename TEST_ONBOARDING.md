# Quick Test: Onboarding Navigation Fix

## Run the App

```powershell
cd d:\learnlock\app
flutter run
```

## Watch Console Output

Keep your console/terminal visible while testing. You'll see debug messages.

## Test Steps

### 1. Start Fresh (Optional - Clear App Data)

If you've already completed onboarding before:

**Option A - Uninstall/Reinstall**:
```powershell
# Uninstall
adb uninstall com.example.learnlock

# Reinstall
flutter run
```

**Option B - Clear App Data**:
- Android: Settings → Apps → LearnLock → Storage → Clear Data

### 2. Complete Onboarding Quickly

**Step 1 - Intro**: Tap "Let's Get Started →"

**Step 2 - Name**: Enter any name (e.g., "Test")

**Step 3 - Topics**: Select 2-5 topics:
- Tap any chips (e.g., History, Science, Math)
- Tap "Continue →"

**Step 4 - Difficulty**: Select difficulty for each topic:
- Tap any level (Beginner/Intermediate/Advanced) per topic
- Tap "Continue →"

**Step 5 - Apps**: Select apps to lock:
- Tap any apps from the list (e.g., first 2-3 apps)
- Tap "Continue →"

**Step 6 - Timer**: Set unlock time:
- Use +/- buttons or accept default (15 min)
- Tap "Continue →"

**Step 7 - Review**: Review selections:
- Check your selections look right
- Tap "Looks Good, Continue →" (yellow button)

**Step 8 - Permissions**: Grant permissions:
- For each permission row, tap "Open"
- Enable the permission in Android Settings
- Return to app
- Tap "Continue →"

**Step 9 - All Set**:
- **Wait 2-5 seconds** → Spinner shows "Preparing questions..."
- **Watch console** for these messages:
  ```
  ✅ Onboarding complete - marked as onboarded
  ✅ Verified onboarded status: true
  🚀 Navigating to home...
  ```
- **Spinner disappears** → "You're All Set!" appears
- **Button appears**: "Let's Get Started →"

### 3. Critical Moment - Tap Button

**Tap "Let's Get Started →"**

### 4. Expected Result ✅

You should immediately navigate to the **Home Dashboard** showing:
- Focus Score card
- Today's stats (Correct, Wrong, Emergency, Focus Time)
- Topic Performance
- Questions Left
- Selected Topics

**Console should show**:
```
✅ Onboarding complete - marked as onboarded
✅ Verified onboarded status: true
🚀 Navigating to home...
```

## What If It Doesn't Work?

### Still Stuck on "All Set" Screen

Check console output:

**If you see**:
```
✅ Verified onboarded status: false
```
→ SharedPreferences not persisting. Try:
- Clear app data completely
- Reinstall app
- Check device storage space

**If you see navigation loop**:
```
✅ Onboarding complete...
✅ Onboarding complete... (repeating)
```
→ Navigation stack issue. Try:
- Force close app
- Restart app
- Should land on home (already onboarded)

**If button doesn't respond**:
- Check console for any error messages
- Try tapping multiple times
- Try waiting a few more seconds

### Debug Mode

If issues persist, you can enable more verbose logging:

1. Add breakpoint in `_finish()` method
2. Step through debugger to see where it stops
3. Check SharedPreferences values in debugger

## Success Criteria ✅

- [ ] Onboarding completes all 9 steps
- [ ] "All Set" screen shows after question generation
- [ ] Button appears after spinner disappears
- [ ] Console shows ✅ messages
- [ ] Tapping button navigates to Home Dashboard
- [ ] Home Dashboard shows your stats, topics, apps

## Quick Backend Test (Optional)

If you want to test with real question generation:

**Terminal 1 - Backend**:
```powershell
cd d:\learnlock\backend
.venv\Scripts\Activate.ps1
uvicorn app.main:app --reload
```

**Terminal 2 - App**:
```powershell
cd d:\learnlock\app
flutter run
```

Backend will generate real questions instead of using fallbacks.

## Time Required

- **Full onboarding**: ~2 minutes
- **Question generation**: ~3-5 seconds
- **Navigation test**: Instant

**Total**: ~3 minutes per test

## Report Issues

If navigation still fails after this fix, note:
1. Console output (copy all ✅ messages)
2. What screen you're stuck on
3. Any error messages
4. Device info (emulator vs physical, Android version)

---

**Ready to test!** Run the app and complete onboarding. 🚀
