# FocusFlow

FocusFlow is a comprehensive productivity and study companion app built with Flutter. It integrates task management, habit tracking, focus timers, and AI-powered study assistance to help you stay organized and achieve your goals.

## Features

- **Authentication**: Secure login and registration powered by Firebase Auth.
- **AI Study Agent**: Get intelligent help and insights using built-in AI tools.
- **Task Management**: Keep track of your to-dos efficiently.
- **Habit Tracker**: Build and maintain positive daily routines.
- **Focus Timer**: Stay on track with customizable focus sessions.
- **Study Buddy**: Collaborate or study alongside virtual companions.
- **Notes**: Jot down ideas, summaries, and study materials in markdown format.
- **Progress Tracking**: Visualize your productivity and learning journey.
- **Connected Accounts**: Integrate seamlessly with external platforms and tools.
- **Media Support**: Built-in video player and PDF viewer for study materials.

## Tech Stack

- **Framework**: [Flutter](https://flutter.dev/) (Dart)
- **Backend & Auth**: [Firebase](https://firebase.google.com/) (Auth, Realtime Database)
- **Local Storage**: `shared_preferences`, `flutter_secure_storage`, `sqflite`
- **UI/UX**: Custom themed widgets with modern typography (Outfit, BBHHegarty)
- **Other Key Packages**: 
  - `http` for API requests
  - `syncfusion_flutter_pdfviewer` for reading documents
  - `youtube_player_flutter` for video integration
  - `gpt_markdown` for rendering rich text
  - `file_picker` & `image_picker` for media handling

## Getting Started

### Prerequisites

- Flutter SDK
- Dart SDK
- Firebase setup (Android/iOS configurations)

### Installation

1. **Clone the repository:**
   ```bash
   git clone <repo_url>
   cd FocusFlow
   ```

2. **Install dependencies:**
   ```bash
   flutter pub get
   ```

3. **Run the app:**
   ```bash
   flutter run
   ```

### YouTube video search

The video feed includes a curated library without setup. The Study tab filters live results to lessons that can play inside FocusFlow. For live results inside FocusFlow, enable the YouTube Data API v3 in your Google Cloud project and add its API key as `YOUTUBE_API_KEY` in the git-ignored `.env` file. Run `flutter run --dart-define-from-file=.env` to load the key. Use a key restricted to the YouTube Data API for local testing.

### Personal Android release with both APIs

With `YOUTUBE_API_KEY` and `OPENAI_API_KEY` in `.env`, build from the project root:

```bash
flutter build apk --release --dart-define-from-file=.env
```

Focus AI and Study Buddy use the build’s OpenAI key when Gemini fails before producing a reply. An OpenAI key saved in the app takes precedence. Keep this APK for personal use because it contains the build-time keys.

### Vercel web deployment

Deploy from the repository root. In the Vercel project, go to **Settings → Environment Variables** and add these as **Secrets** for Production and any Preview environments that need live API access.

- `GEMINI_API_KEY` enables Focus AI and Study Buddy.
- `OPENAI_API_KEY` enables their fallback when Gemini fails before producing a reply.
- `YOUTUBE_API_KEY` enables live video search. Use a key restricted to YouTube Data API v3.

Redeploy after saving the secrets. Add the deployed hostname to Firebase Authentication’s **Authorized domains** for browser sign-in. The functions require a Firebase session with a verified email or phone number. Provider keys are read by the functions at runtime. Keep them out of Flutter’s web build arguments.

Run `npm test` with Node 22 to test the functions using Vercel’s default module-loading restrictions. The `jose` override lets Firebase Admin’s CommonJS dependency load under those restrictions.

The web app opens videos in a YouTube tab and accepts AI file attachments up to 2 MB. The curated library is available without a YouTube key.

## Contributing

Contributions are welcome! Feel free to open issues or submit pull requests.
