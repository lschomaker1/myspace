# myspace

Give your macOS Mission Control-hosted desktops custom names. The currently-active desktop name is displayed in the menu bar. Three-finger trackpad swipes between desktops display their name, centered at the top of the screen in a HUD-style overlay, for one second.
![Mission Control with six labeled Spaces](docs/mission-control.png)
![Preview of full desktop space with custom labels](docs/preview1.png)

## Installation methods

There are various methods of installing myspace shown below.

Before installing, note that myspace targets macOS 14 Sonoma or later, with the universal build supporting both Apple Silicon and Intel architectures. As of now, only an Apple M5 processor running macOS Tahoe version 26.5.2 have been tested.

### Terminal

For a simple one-shot installation, run the following command in Terminal.
```sh
curl -fsSL https://schomaker.space/install.sh | zsh
```

### Homebrew

myspace is installable via Homebrew as well if you prefer that.

```sh
brew install --cask lschomaker1/tap/myspace
```

### Build locally

Install the Xcode Command Line Tools with `xcode-select --install` if you need them. Then, in the project directory, run

```sh
./build.sh
open .build/myspace.app
```

To keep the app, quit it and move `.build/myspace.app` to Applications. Open it from there before enabling Accessibility or Open at Login.

### GitHub Releases

When a [release](https://github.com/lschomaker1/myspace/releases) is available, download the universal ZIP and its matching `.sha256` file. Check the download in Terminal with both files in the same directory.

```sh
shasum -a 256 -c myspace-1.1.1-universal.zip.sha256
```

Unzip the archive, move **myspace.app** to Applications, and open it. If macOS blocks an unnotarized download, build from source instead.



## Name a Space

Click myspace in the menu bar where the current desktop's name is displayed and type beside an entry. Edits save immediately. Press Return or click the play button to preview the banner.

Click **Done** to close the editor. If the menu bar is crowded, open myspace again from wherever it is installed to bring the editor back. Use the **Open at login** option if you want myspace to... open at login.

## Mission Control

Select **Show custom labels in Mission Control** to... show custom labels in the Mission Control view. For this feature to work, you must provide Accessibility permissions to **myspace** in **System Settings → Privacy & Security → Accessibility**. If the checkbox turns off or displays an error, grant access and select it again. The menu bar and HUD banner work without this permission.

Swipe up to see the custom labels. Move the pointer over the strip to expand the thumbnails. myspace draws click-through labels over the original titles in both views. To disable this, either disable the option or quit the app to return to default.

If you still see a default name, check that the Space has a custom name in the editor. A rebuilt app may need fresh permission. Remove the old entry from Accessibility, add the installed copy, and select the checkbox again.

## How it works

myspace listens for [Space changes](https://developer.apple.com/documentation/appkit/nsworkspace/activespacedidchangenotification) and reads the display layout through SkyLight. The optional labels use the positions of the Space buttons in the [Mission Control Accessibility hierarchy](https://github.com/Hammerspoon/hammerspoon/blob/master/extensions/spaces/spaces.lua). While the strip is visible, myspace puts its labels on a separate overlay so they stay in place as fullscreen windows shrink. These interfaces can change in macOS updates.

Names stay on your Mac in the `io.github.lschomaker1.myspace` preferences domain. They follow each Space’s identifier when you reorder desktops. Closing a Space discards its identifier, so a new fullscreen session can start with the app’s default name.

## Development

Run `./test.sh` for the layout, naming, permission, and placement tests. Run `./test.sh --live` in a desktop session to also check two brief banners. Keep the foreground app focused during that test.