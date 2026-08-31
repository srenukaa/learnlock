# LearnLock Quick Start Guide

## 🚀 Getting Started in 5 Minutes

### Prerequisites

- Android device or emulator (API 26+)
- Flutter installed
- Android SDK configured

### 1. Start the Backend (Optional for first run)

The app works offline with fallback questions, but for full functionality:

```powershell
cd d:\learnlock\backend
.venv\Scripts\Activate.ps1
uvicorn app.main:app --reload
```

Backend runs at `http://localhost:8000`

### 2. Launch the App

```powershell
cd d:\learnlock\app
flutter run
```

Select your Android device/emulator when prompted.

### 3. First-Time Onboarding

You'll go through 9 screens:

1. **Intro** - Tap "Let's Get Started →"
2. **Name** - Enter your name
3. **Topics** - Select 2-5 topics (e.g., History, Science, Geography)
4. **Difficulty** - Choose difficulty per topic (Beginner/Intermediate/Advanced)
5. **Apps** - Select apps to lock (e.g., Instagram, YouTube, Twitter)
6. **Timer** - Set unlock duration (5-60 minutes)
7. **Review** - Check your selections (tap edit icons to change)
8. **Permissions** - Grant required permissions:
   - Usage Access (tap "Open" → Settings → Enable)
   - Display Over Apps (tap "Open" → Settings → Enable)
   - Battery Exemption (tap "Open" → Disable optimization)
   - Background Monitor (auto-starts)
9. **All Set** - Wait for questions to generate → "Let's Get Started →"

### 4. Test the Lock Flow

1. On the home screen, verify your stats show up
2. Try opening a locked app (e.g., Instagram)
3. The lock screen appears with an MCQ quiz
4. Answer the question:
   - **Correct**: Get timed unlock (e.g., 15 minutes)
   - **Wrong**: Get one retry with explanation
   - **Wrong twice**: Emergency unlock option (5 minutes)

### 5. Explore the App

**Home Dashboard**:
- View focus score (accuracy percentage)
- Check today's stats (correct, wrong, emergency unlocks)
- See topic performance
- Monitor questions left

**Apps Screen** (bottom nav):
- View locked apps
- Add/remove apps
- See usage stats

**Settings Screen** (bottom nav):
- Change theme (System/Light/Dark)
- Adjust unlock time
- Manage topics and difficulty
- Check permissions status
- Configure backend URL (for custom deployment)

## 🎨 UI Design Highlights

### Soft Pale-Yellow Theme
- Background: `#FBF6CA` (warm, inviting)
- Cards: Frosted white glass with blur effect
- Text: `#161616` (deep obsidian)
- Accent: `#FFD439` (golden yellow)

### Pill Buttons
- Fully rounded stadium shape
- Primary: Black fill, white text
- Accent: Golden yellow, black text
- Trailing arrow `→` on CTAs

### Frosted Glass Cards
- Semi-transparent white overlay
- Backdrop blur filter (12px)
- Subtle soft shadows
- No hard shadows anywhere

### Bottom Navigation
- Floating white rounded bar
- Yellow pill for active tab
- Clean icon + label layout

## 🔧 Development Commands

### Run Tests

```powershell
# Flutter tests
cd d:\learnlock\app
flutter test

# Backend tests
cd d:\learnlock\backend
.venv\Scripts\python -m pytest -q
```

### Build APK

```powershell
# Debug APK (for testing)
cd d:\learnlock\app
flutter build apk --debug

# Release APK (for distribution)
flutter build apk --release
```

### Check Code Quality

```powershell
cd d:\learnlock\app
flutter analyze
```

## 🐛 Troubleshooting

### App doesn't lock when I open a locked app

**Possible causes**:
1. Usage Access permission not granted
   - Go to Settings → Permissions & Access → Tap "Open" next to Usage Access
2. Background monitor not running
   - Go to Settings → Permissions & Access → Check "Background Monitor" status
3. Battery optimization killing the service
   - Go to Settings → Battery Exemption → Tap "Open" → Disable optimization

### Lock screen doesn't appear

1. Display Over Apps permission not granted
   - Go to Settings → Permissions & Access → Tap "Open" next to Display Over Apps
2. Check Android notifications - some OEMs require explicit overlay permission

### Questions not generating

1. Backend not running
   - Start backend: `cd backend && .venv\Scripts\Activate.ps1 && uvicorn app.main:app --reload`
2. Incorrect backend URL
   - Go to Settings → Backend → Verify URL is `http://10.0.2.2:8000` (emulator) or your Cloud Run URL
3. Offline mode
   - App uses fallback questions when backend unavailable (limited to ~10 questions)

### Dark mode looks wrong

1. System theme setting
   - Go to Settings → Theme → Change from "System" to "Light" or "Dark"
2. App will match system theme by default

## 📱 Emulator Setup (for Testing)

### Recommended Emulator Config

1. **Device**: Pixel 5 or newer
2. **API Level**: 26+ (Android 8.0+)
3. **System Image**: x86_64 (fastest)
4. **RAM**: 4GB minimum
5. **Internal Storage**: 8GB minimum

### Backend URL for Emulator

When running backend locally, use `http://10.0.2.2:8000` in Settings → Backend.

`10.0.2.2` is the emulator's alias for `localhost` on your host machine.

## 🎯 Key Features to Test

### ✅ Onboarding Flow
- Smooth page transitions
- Form validation (name required, 2-5 topics)
- Review screen with edit navigation
- Permission granting
- Question generation with progress

### ✅ Lock Screen
- Opens when locked app is launched
- MCQ quiz with 4 choices
- Selection state (yellow accent)
- Submit button enables when answer selected
- Correct answer → unlock + explanation
- Wrong answer → retry with explanation
- Second wrong → emergency unlock option

### ✅ Home Dashboard
- Focus score circular progress
- Today's stats mini-cards
- Topic performance bars
- Questions left card
- Refill functionality

### ✅ Apps Management
- Search apps
- Add/remove locked apps
- Real-time updates
- Usage stats (when unlocked)

### ✅ Settings
- Theme switching (System/Light/Dark)
- Unlock time adjustment
- Topic management
- Permission status checks

## 🚀 Next Steps

### Customize Your Experience

1. **Add More Topics**:
   - Edit `app/lib/src/features/questions/domain/topic_catalog.dart`
   - Add new `TopicCategory` entries
   - Questions auto-generate for any topic

2. **Change Color Scheme**:
   - Edit `app/lib/src/core/theme/app_colors.dart`
   - Update `canvas`, `accent`, `ink` colors
   - Theme system updates automatically

3. **Deploy Backend to Cloud**:
   - See `docs/deploy.md` for Cloud Run deployment
   - Update Settings → Backend URL to your deployed URL

4. **Build Release APK**:
   ```powershell
   cd d:\learnlock\app
   flutter build apk --release
   ```
   - Output: `build\app\outputs\flutter-apk\app-release.apk`
   - Install on devices: `adb install app-release.apk`

### Share with Friends

1. Build release APK
2. Share the APK file
3. Users install and complete onboarding
4. They get focus tracking + habit building

## 📚 Documentation

- `AGENTS.md` - Architecture & development rules
- `docs/implementation_plan.md` - Full UI redesign spec
- `UI_REDESIGN_STATUS.md` - Current implementation status
- `docs/deploy.md` - Backend deployment guide

## 🎉 Enjoy!

You now have a **best-in-class focus app** with:
- Beautiful pale-yellow frosted-glass UI
- Smooth onboarding flow
- Effective app locking with MCQ quizzes
- Analytics and progress tracking
- Offline support with fallback questions

Stay focused, keep learning, and unlock your best self! 🔒📚✨

---

*Last updated: 2026-08-30*
