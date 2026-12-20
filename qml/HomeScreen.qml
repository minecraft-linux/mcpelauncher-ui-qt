import QtQuick
import QtQuick.Window
import QtQuick.Dialogs
import QtQuick.Layouts
import QtQuick.Controls
import Qt.labs.folderlistmodel
import "Components"
import io.mrarm.mcpelauncher 1.0

BaseScreen {
    id: playScreen

    property GoogleLoginHelper googleLoginHelper
    property VersionManager versionManager
    property ProfileManager profileManager
    property GooglePlayApi playApi
    property GoogleVersionChannel playVerChannel
    property XHelper xhelper

    property bool isVersionsInitialized: false
    property var xprogress: null
    property bool progressbarVisible: xprogress || playDownloader.active || updateManager.active
    property bool hasUpdate: false
    property string updateDownloadUrl: ""
    property string warnMessage: ""
    property string warnUrl: ""

    property bool statusChecking: !isVersionsInitialized || playVerChannel.licenseStatus === 0 || playVerChannel.licenseStatus === 1
    property string activeVersionName: getDisplayedVersionName()
    property bool activeVersionNeedsDownload: needsDownload()
    property bool activeVersionSupported: checkSupport()
    property var backend: profileManager.activeProfile && profileManager.activeProfile.backend || ""
    property var isXodus: backend.startsWith("gdk/")
    property bool xodusRunning: false;

    headerContent: TabBar {
        background: null
        MTabButton {
            text: qsTr("Play")
        }
    }

    ModManager {
        id: modManager
    }

    Connections {
        target: playScreen.xhelper
        function onStarted() {
            xodusRunning = true
        }
        function onFinished() {
            xodusRunning = false
        }
    }

    Image {
        id: backgroundArt
        Layout.fillWidth: true
        Layout.fillHeight: true
        source: wallpaperFolderModel.getRandomImage()
        smooth: sourceSize.height > 256
        fillMode: Image.PreserveAspectCrop

        FolderListModel {
            id: wallpaperFolderModel
            nameFilters: ["*.jpg", "*.jpeg", "*.png"]
            folder: launcherSettings.gameDataDir + "/background_art"
            showDirs: false
            showOnlyReadable: true
            function getRandomImage() {
                if (count > 0)
                    return "file://" + get(Math.random() * count, "filePath")
                return "qrc:/Resources/artwork0.png"
            }
        }

        Flickable {
            height: Math.min(parent.height, contentHeight)
            width: Math.min(parent.width - 30, 640)
            contentWidth: width
            contentHeight: notifyColumn.height
            x: (parent.width - width) / 2

            Column {
                id: notifyColumn
                width: parent.width
                spacing: 10
                topPadding: 15
                bottomPadding: 15

                NotifyBanner {
                    id: playStatusNotify

                    function actionViewLog() {
                        mainNavigation.updateIndex(3) // 3 = game log page
                    }
                    function actionSignIn() {
                        if (googleLoginHelper.account !== null) {
                            playVerChannel.playApi = null
                            playVerChannel.playApi = playApi
                        } else {
                            googleLoginHelper.acquireAccount(window)
                        }
                    }
                    function actionUnsupportedWiki() {
                        Qt.openUrlExternally("https://github.com/minecraft-linux/mcpelauncher-manifest/issues/797")
                    }
                    function actionRetryCheck() {
                        actionSignIn()
                    }

                    property var statusMsg: {
                        if (playScreen.statusChecking)
                            return {}
                        if (gameLauncher.running || xodusRunning)
                            return {
                                "title": qsTr("Game is running"),
                                "description": qsTr("Exit game to edit or change profile."),
                                "actionText": qsTr("View log"),
                                "action": actionViewLog,
                                "color": "#262"
                            }
                        if (googleLoginHelper.account === null && Object.keys(window.xhelper.loginCache).length === 0)
                            return {
                                "title": qsTr("Action required"),
                                "description": qsTr("Please sign into your Google Play account."),
                                "actionText": qsTr("Sign in"),
                                "action": actionSignIn
                            }
                        if (googleLoginHelper.account !== null && (!playVerChannel.hasVerifiedLicense && LAUNCHER_ENABLE_GOOGLE_PLAY_LICENCE_CHECK && !launcherSettings.trialMode) || (activeVersionNeedsDownload && playVerChannel.licenseStatus !== 3))
                            return {
                                "title": qsTr("Can't verify license"),
                                "description": qsTr("You should have purchased Minecraft%1 in your Google Play account to download it here. If you have used a wrong account, please sign out and sign in again.").arg(launcherSettings.trialMode ? " (Trial)" : ""),
                                "actionText": qsTr("Retry"),
                                "action": actionRetryCheck
                            }
                        if (launcherSettings.chromeOSMode && !googleLoginHelper.chromeOS) {
                            return {
                                "title": qsTr("ChromeOS Mode not supported"),
                                "description": qsTr("Your Google Play account doesn’t have the required license for ChromeOS Mode. If you don’t own a Chromebook, FydeOS may offer a one‑time option to purchase this license. Note that ChromeOS builds currently have Vibrant Visuals permanently disabled."),
                            }
                        }
                        if (!playScreen.activeVersionName)
                            return {}
                        if (!playScreen.activeVersionSupported)
                            return {
                                "title": qsTr("Unsupported version"),
                                "description": qsTr("The Minecraft version you have selected for the current profile is unsupported or untested. Support for new version is a feature request."),
                                "actionText": qsTr("See wiki"),
                                "action": actionUnsupportedWiki
                            }
                        if (activeVersionNeedsDownload && profileManager.activeProfile.versionType === ProfileInfo.LATEST_GOOGLE_PLAY && googleLoginHelper.hideLatest)
                            return {
                                "title": qsTr("Action required"),
                                "description": qsTr("Please sign in again into your Google Play account."),
                                "actionText": qsTr("Sign in"),
                                "action": actionSignIn
                            }
                        return {}
                    }

                    title: statusMsg.title || ""
                    description: statusMsg.description || ""
                    actionText: statusMsg.actionText || ""
                    color: statusMsg.color || "#832"
                    visible: !!statusMsg.title
                    dismissible: false
                    onClicked: {
                        if (statusMsg.action)
                            statusMsg.action()
                    }
                }

                NotifyBanner {
                    color: "#832"
                    title: qsTr("Warning")
                    description: warnMessage
                    actionText: playScreen.warnUrl ? qsTr("See Wiki") : ""
                    visible: warnMessage && launcherSettings.showNotifications
                    dismissible: false
                    onClicked: {
                        Qt.openUrlExternally(playScreen.warnUrl)
                    }
                }

                NotifyBanner {
                    color: "#444"
                    title: qsTr("Unconfigured Joysticks Found")
                    description: {
                        const ret = GamepadManager.gamepads.filter(gamepad => !gamepad.hasMapping).map(gamepad => gamepad.name)
                        if (ret.length === 1)
                            return qsTr("One Joystick cannot be used as Gamepad Input:\n%1.").arg(ret.join(", "))
                        return qsTr("%1 Joysticks cannot be used as Gamepad Input:\n%2.").arg(ret.length).arg(ret.join(", "))
                    }
                    actionText: "Configure"
                    visible: GamepadManager.gamepads.some(gamepad => !gamepad.hasMapping) && launcherSettings.showNotifications
                    onClicked: gamepadTool.show()
                }

                NotifyBanner {
                    color: "#652"
                    visible: launcherSettings.trialMode && launcherSettings.showNotifications
                    dismissible: false
                    title: qsTr("Trial Mode Enabled")
                    description: {
                        const msg = qsTr("Disable trial mode from settings to launch the full version instead. ")
                        return playVerChannel.licenseStatus == 4 ? qsTr("You must first buy \"Minecraft Trial\" on an Android device or VM to download it here. ") + msg : msg
                    }
                }

                NotifyBanner {
                    color: "#832"
                    title: qsTr("Play Version is behind")
                    description: qsTr("Google Play Version Channel is behind. Got %1. Expected %2.").arg(playVerChannel.latestVersion).arg(launcherLatestVersionBase().versionName)
                    visible: (googleLoginHelper.account !== null) && launcherLatestVersionBase().versionCode > playVerChannel.latestVersionCode && launcherSettings.showNotifications
                }

                NotifyBanner {
                    visible: hasUpdate && !(progressbarVisible || updateChecker.active) && launcherSettings.showNotifications
                    title: qsTr("Update available")
                    description: qsTr("A new version of the launcher is available.")
                    actionText: qsTr("Download")
                    onClicked: {
                        if (updateDownloadUrl.length == 0) {
                            updateCheckerConnectorBase.enabled = true
                            updateChecker.startUpdate()
                        } else {
                            Qt.openUrlExternally(updateDownloadUrl)
                        }
                    }
                }

// UpdateManager
                UpdateManager {
                    id: updateManager

                    property var active: false

                    onProgress: function(p) {
                        progressBar.value = p
                    }

                    versionList: versionManager.availableArchivalVersions
                    // Unqualified profileManager here had caused a recursion in some qt releases that may cause a crash
                    // profileManager: playScreen.profileManager
                    maxCompatVersion: 1

                    property var hasUpdate: false
                    property var update: null

                    Component.onCompleted: {
                        updateManager.hasUpdate = false;
                        if(playScreen.isXodus) {
                            return;
                        }
                        updateManager.checkForUpdates();
                    }

                    onUpdateFailed: {
                        updateManager.active = false;
                        updateManager.hasUpdate = false;
                        if(playScreen.isXodus) {
                            return;
                        }
                        updateManager.checkForUpdates();
                    }
                    onUpdateAvailable: (mod, version, arch, url , metadata) => {
                        hasUpdate = true;
                        update = {mod, version, arch, url, metadata};
                    }

                    onFinished: {
                        updateManager.active = false;
                        activateMod();
                    }

                    function activateMod() {
                        var toggle = false;
                        var profileManager = playScreen.profileManager
                        var prefix = modManager.getRoot() + "/" + updateManager.update.mod + "/"
                        var abis = googleLoginHelper.getAbis(false)
                        var arch = profileManager.activeProfile.arch || abis.length > 0 && abis[0]
                        var entry = prefix + updateManager.update.version + "/" + arch + "/"

                        var has = profileManager.activeProfile.mods.includes(entry)
                        profileManager.activeProfile.mods = profileManager.activeProfile.mods.filter(function (e) {
                            return !e.startsWith(prefix)
                        })
                        if(!has || !toggle) {
                            profileManager.activeProfile.mods.push(entry)
                        }
                        console.log("Mods: " + JSON.stringify(profileManager.activeProfile.mods))
                        profileManager.activeProfile.save()
                    }
                }

                Connections {
                    target: profileManager.activeProfile
                    function onChanged() {
                        updateManager.hasUpdate = false;
                        if(playScreen.isXodus) {
                            return;
                        }
                        updateManager.checkForUpdates();
                    }
                }
                Connections {
                    target: profileManager
                    function onActiveProfileChanged() {
                        updateManager.hasUpdate = false;
                        if(playScreen.isXodus) {
                            return;
                        }
                        updateManager.checkForUpdates();
                    }
                }

                NotifyBanner {
                    visible: updateManager.hasUpdate && !(progressbarVisible || updateChecker.active) && launcherSettings.showNotifications
                    title: qsTr("DRM Update Available")
                    description: qsTr("To support additional versions up to %1.").arg(updateManager.update.version)
                    actionText: updateManager.update.url ? qsTr("Download") : qsTr("Activate")
                    onClicked: {
                        updateManager.hasUpdate = false;
                        if(updateManager.update.url) {
                            updateManager.active = true;
                            updateManager.downloadUpdate(updateManager.update.mod, updateManager.update.version, updateManager.update.arch, updateManager.update.url, updateManager.update.metadata);
                        } else {
                            updateManager.activateMod();
                        }
                    }
                }
/// UpdateManager END

                NotifyBanner {
                    color: "#832"
                    dismissible: false
                    title: qsTr("Error")
                    visible: (playApi.googleLoginError.length > 0 || playVerChannel.licenseStatus == 2) && googleLoginHelper.account !== null && launcherSettings.showNotifications
                    description: {
                        var msg = playApi.googleLoginError || playVerChannel.licenseStatus == 2 && qsTr("Access to the Google Play Apk Library has been rejected.")
                        if (!launcherSettings.trialMode && (playVerChannel.licenseStatus == 2))
                            msg += qsTr("\nYou can try this launcher for free by enabling the trial mode.")
                        return msg
                    }
                }

                NotifyBanner {
                    id: banner
                    color: "#382"
                    dismissible: true
                    title: qsTr("Update")
                    visible: false

                    Component.onCompleted: {
                        if(!LAUNCHER_FLATPAK_CONFIG_URL || !launcherSettings.checkForUpdates || !launcherSettings.showNotifications) {
                            return;
                        }
                        var xhr = new XMLHttpRequest()
                        xhr.onreadystatechange = function() {
                            if (xhr.readyState === XMLHttpRequest.DONE) {
                                if (xhr.status === 200) {
                                    try {
                                        var json = JSON.parse(xhr.responseText)
                                        var modules = json["modules"] || []
                                        for (var i = 0; i < modules.length; i++) {
                                            var module = modules[i]
                                            if (module.name === "mcpelauncher-ui-manifest") {
                                                var opts = module["build-options"]?.["config-opts"] || []
                                                for (var j = 0; j < opts.length; j++) {
                                                    var match = opts[j].match(/-DLAUNCHER_VERSION_NAME=([^\s]+)/)
                                                    if (match && LAUNCHER_VERSION_NAME !== match[1]) {
                                                        banner.title = qsTr("Update available")
                                                        banner.description = "Available " + match[1] + " installed " + LAUNCHER_VERSION_NAME
                                                        banner.visible = true
                                                        return
                                                    }
                                                }
                                            }
                                        }
                                        console.log("Version name not found")
                                    } catch (e) {
                                        console.log("Failed to parse JSON:", e)
                                    }
                                } else {
                                    console.log("HTTP error:", xhr.status)
                                }
                            }
                        }

                        xhr.open("GET", LAUNCHER_FLATPAK_CONFIG_URL)
                        xhr.send()
                    }

                    actionText: qsTr("Update")
                    onClicked: {
                        Qt.openUrlExternally("https://minecraft-linux.github.io/#flatpak")
                    }
                }
            }
        }
    }

    ProfileEditPopup {
        id: profileEditPopup
        onAboutToHide: profileComboBox.onAddProfileResult(profileEditPopup.profile)
        versionManager: playScreen.versionManager
        profileManager: playScreen.profileManager
        playVerChannel: playScreen.playVerChannel
        xhelper: playScreen.xhelper
    }

// Extra Version Code
    function onProfileChanged() {
        var profile = profileManager.activeProfile;
        console.log("Profile mods " + JSON.stringify(profile.mods))
        var extraVersions = [];
        for(var i = 0; i < profile.mods.length; i++) {
            console.log(" - " + profile.mods[i]);
            var modInfo = modManager.loadModInfoByPath(profile.mods[i]);
            console.log(JSON.stringify(modInfo));
            if(modInfo.metadata && modInfo.metadata.version && modInfo.metadata.version.extraVersions) {
                const abis = googleLoginHelper.getAbis(launcherSettings.showUnsupported);
                for(var abi of abis) {
                    extraVersions.push(...modInfo.metadata.version.extraVersions.filter(ver => ver.codes && ver.codes[abi]).map(v => (
                    {
                        versionName: v.version_name,
                        versionCode: v.codes[abi],
                        abi: abi,
                        isBeta: v.beta
                    })))
                    if(modInfo.metadata.version.provides) {
                        for(var compatVer = 1; compatVer <= LAUNCHER_VERSION_COMPAT; compatVer++) {
                            if(compatVer.toString() in modInfo.metadata.version.provides) {
                                extraVersions.push(...modInfo.metadata.version.provides[compatVer].extraVersions.filter(ver => ver.codes && ver.codes[abi]).map(v => (
                                {
                                    versionName: v.version_name,
                                    versionCode: v.codes[abi],
                                    abi: abi,
                                    isBeta: v.beta
                                })))
                            }
                        }
                    }
                }
            }
        }
        versionManager.setExtraVersions(extraVersions);
    }

    Connections {
        target: profileManager.activeProfile
        function onChanged() {
            onProfileChanged();
        }
    }
    Connections {
        target: profileManager
        function onActiveProfileChanged() {
            onProfileChanged();
        }
        Component.onCompleted: {
            onProfileChanged()
        }
    }
/////

    Rectangle {
        color: '#282828'
        Layout.fillWidth: true
        height: 66

        RowLayout {
            spacing: -1
            anchors.verticalCenter: parent.verticalCenter
            height: 44
            x: 10

            ProfileComboBox {
                id: profileComboBox
                property bool loaded: false
                Layout.preferredWidth: 170
                Layout.fillHeight: true
                onAddProfileSelected: {
                    profileEditPopup.reset()
                    profileEditPopup.open()
                }
                Component.onCompleted: {
                    setProfile(profileManager.activeProfile)
                    window.currentGameDataDir = Qt.binding(function () {
                        return (profileManager.activeProfile && profileManager.activeProfile.dataDirCustom) ? QmlUrlUtils.localFileToUrl(profileManager.activeProfile.dataDir) : ""
                    })
                    loaded = true
                }
                onCurrentProfileChanged: {
                    if (loaded && currentProfile !== null) {
                        profileManager.activeProfile = currentProfile
                    }
                }
                enabled: !(progressbarVisible || gameLauncher.running || xodusRunning || googleLoginHelper.account === null && Object.keys(window.xhelper.loginCache).length === 0)
            }

            MButton {
                Layout.preferredHeight: parent.height
                Layout.preferredWidth: parent.height
                z: hovered ? 1 : -1
                enabled: profileComboBox.enabled
                onClicked: {
                    profileEditPopup.setProfile(profileComboBox.getProfile())
                    profileEditPopup.open()
                }
                Image {
                    anchors.centerIn: parent
                    source: "qrc:/Resources/icon-edit.svg"
                    height: 24
                    width: 24
                    opacity: enabled ? 1.0 : 0.3
                }
            }
        }

        PlayButton {
            property XHelper xhelper: playScreen.xhelper
            property var backend: profileManager.activeProfile && profileManager.activeProfile.backend || ""
            property var isXodus: backend.startsWith("gdk/")
            property var xodusContentID: isXodus && backend.substring(4)
            id: pbutton
            x: parent.width > 700 ? (parent.width - width) / 2 : (parent.width - width - 12)
            y: 54 - height
            width: Math.min(Math.max(Math.max(implicitWidth, 230), playScreen.width / 4), 320)
            Layout.alignment: Qt.AlignHCenter
            property ListModel gdk: ListModel {
                ListElement {
                    name: "Minecraft for Windows"
                    backend: "gdk/7792d9ce-355a-493c-afbd-768f4a77c3b0"
                }
                ListElement {
                    name: "Minecraft for Windows (Preview)"
                    backend: "gdk/98bd2335-9b01-4e4c-bd05-ccc01614078b"
                }
                ListElement {
                    name: "Minecraft Dungeons"
                    backend: "gdk/911f6225-c9c8-4641-a6db-29d4ccafc666"
                }
                ListElement {
                    name: "Minecraft Dungeons 2"
                    backend: "gdk/c1c08142-2be1-4620-b13b-d84d58bd730d"
                }
            }
            text: {
                if(isXodus) {
                    const profile = profileManager.activeProfile
                    console.log("profile.versionDirName" + profile.versionDirName);
                    var s = profile.versionDirName.split(".")
                    return s.length === 5 ? (s[0] + "." + s[1] + "." + s[2] + "." + s[3]) : profile.versionDirName;
                }
                if (playScreen.statusChecking || !playScreen.activeVersionName)
                    return ""
                return (playScreen.activeVersionNeedsDownload ? qsTr("Download and play") : qsTr("Play")).toUpperCase()
            }
            subText: {
                if(isXodus) {
                    if (playScreen.xprogress) {
                        return qsTr("Downloading...")
                    }
                    for(var i = 0; i < gdk.count; i++) {
                        if(gdk.get(i).backend === backend) {
                            return gdk.get(i).name;
                        }
                    }
                    return "GDK"
                }
                if (playScreen.statusChecking)
                    return ""
                return playScreen.activeVersionName ? ("Minecraft " + playScreen.activeVersionName) : qsTr("Unknown")
            }
            enabled: isXodus ? !(progressbarVisible || xodusRunning) : !(gameLauncher.running || playScreen.statusChecking || progressbarVisible || updateChecker.active || !playScreen.activeVersionSupported || !playScreen.activeVersionName || playStatusNotify.visible)
            onClicked: {
                if(isXodus) {
                    const profile = profileManager.activeProfile
                    playScreen.xprogress = xhelper.downloadPackage(xodusContentID, profile.versionDirName);
                    playScreen.xprogress.finished.connect(function() {
                        progressBar.value = 0;
                        playScreen.xprogress = null;
                        xhelper.runPackage(xodusContentID, profile.versionDirName, profile.account, window.getCurrentGameDataDir());
                    });
                    playScreen.xprogress.error.connect(function(error) {
                        progressBar.value = 0;
                        playScreen.xprogress = null;
                        playDownloader.text = error
                        playDownloader.open()
                    });
                    progressBar.value = Qt.binding(function() {
                        var p = 1.0 * playScreen.xprogress.progress / playScreen.xprogress.maximum;
                        return p
                    });
                    return
                }
                if (playScreen.activeVersionNeedsDownload) {
                    playDownloader.playDownloadTask.versionCode = getDownloadVersionCode()
                    if (playDownloader.playDownloadTask.versionCode === 0)
                        return

                    progressBar.value = 0
                    const rawname = getRawVersionsName()
                    const partialDownload = !needsFullDownload(rawname)
                    if (partialDownload)
                        playDownloader.apkExtractionTask.versionName = rawname

                    playDownloader.playDownloadTask.start(partialDownload)
                } else {
                    launchGame()
                }
            }
        }
    }

    MProgressBar {
        id: progressBar
        property bool showProgressbar: progressbarVisible || updateChecker.active
        Layout.fillWidth: true
        label: {
            if (playDownloader.active)
                return playDownloader.label
            return qsTr("Please wait...")
        }
        visible: showProgressbar || closeAnim.running
        indeterminate: value < 0.005

        states: State {
            name: "visible"
            when: progressBar.showProgressbar
        }

        transitions: [
            Transition {
                to: "visible"
                NumberAnimation {
                    target: progressBar
                    property: "Layout.preferredHeight"
                    to: 35
                    duration: 200
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: progressBar
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: 100
                }
            },
            Transition {
                id: closeAnim
                to: "*"
                NumberAnimation {
                    target: progressBar
                    property: "Layout.preferredHeight"
                    to: 0
                    duration: 200
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: progressBar
                    property: "opacity"
                    to: 0
                    duration: 100
                }
            }
        ]
    }

    property var progressBarInstance: progressBar
    property var launcherSettingsInstance: launcherSettings

    PlayDownloader {
        id: playDownloader
        playApi: playScreen.playApi
        versionManager: playScreen.versionManager
        progressBar: playScreen.progressBarInstance
        launcherSettings: playScreen.launcherSettingsInstance
    }

    MessageDialog {
        id: updateError
        title: "Update Error"
    }

    Connections {
        id: updateCheckerConnectorBase
        target: updateChecker
        enabled: false
        function onUpdateError(error) {
            updateCheckerConnectorBase.enabled = false
            updateError.text = error
            updateError.open()
        }
        function onProgress() {
            progressBar.value = progress
        }
    }

    /* utility functions */
    function adjustForChromeOSMode(latestVersion) {
        if(latestVersion && googleLoginHelper.chromeOS) {
            return {
                "versionName": latestVersion.versionName,
                "versionCode": 1000000000 + latestVersion.versionCode
            }
        }
        return latestVersion
    }

    function launcherLatestVersion() {
        const showBeta = playVerChannel.latestVersionIsBeta && launcherSettings.showBetaVersions
        const versions = showBeta ? versionManager.availableArchivalVersions : versionManager.availableArchivalVersions.filter(ver => !ver.isBeta)

        const abis = googleLoginHelper.getAbis(launcherSettings.showUnsupported)
        console.log("launcherAbis: " + JSON.stringify(abis))

        const latestVersion = adjustForChromeOSMode(versions.find(ver => abis.includes(ver.abi)))
        if (latestVersion) {
            console.log("launcherLatestVersion: " + JSON.stringify(latestVersion))
            return latestVersion
        }

        console.log(abis.length === 0 ? "Unsupported Device" : "Bug: No version")

        return null
    }

    function launcherLatestVersionBase() {
        return launcherLatestVersion() ?? {
            "versionName": "Invalid",
            "versionCode": 0
        }
    }

    function launcherLatestVersionscode() {
        console.log("Query version")
        if (!isVersionsInitialized) {
            return 0
        }
        if (checkGooglePlayLatestSupport()) {
            console.log("Use play version")
            return playScreen.playVerChannel.latestVersionCode
        } else {
            console.log("Use compat version")
            const ver = launcherLatestVersion()
            return ver ? ver.versionCode : 0
        }
    }

    function needsDownload() {
        const profile = profileManager.activeProfile
        if (profile.versionType == ProfileInfo.LATEST_GOOGLE_PLAY)
            return !versionManager.versions.contains(launcherLatestVersionscode())
        if (profile.versionType == ProfileInfo.LOCKED_CODE) {
            const dver = versionManager.versions.get(profile.versionCode)
            return !dver || !launcherSettings.showUnsupported && !versionManager.checkSupport(dver)
        }
        if (profile.versionType == ProfileInfo.LOCKED_NAME)
            return false
        return false
    }

    function getRawVersionsName() {
        const profile = profileManager.activeProfile
        if (profile.versionType == ProfileInfo.LATEST_GOOGLE_PLAY) {
            return getDisplayedNameForCode(launcherLatestVersionscode())
        }
        if (profile.versionType == ProfileInfo.LOCKED_CODE) {
            const ver = findArchivalVersion(profile.versionCode)
            if (ver !== null) {
                return ver.versionName
            }
        }
        return null
    }

    /* Skip downloading assets, only download missing native libs */
    function needsFullDownload(vername) {
        if (!vername)
            return true
        return !versionManager.versions.getAll().some(version => version.versionName === vername)
    }

    function findArchivalVersion(code) {
        const versions = versionManager.availableArchivalVersions
        for (var i = versions.length - 1; i >= 0; --i) {
            if (versions[i].versionCode === code || versions[i].versionCode === (code - 1000000000))
                return versions[i]
        }
        return null
    }

    function getDisplayedNameForCode(code) {
        const suffix = code > 1000000000 ? qsTr(" (ChromeOS)") : launcherSettings.chromeOSMode ? qsTr(" (Android)") : "";
        const archiveInfo = findArchivalVersion(code)
        const ver = versionManager.versions.get(code)
        if (archiveInfo !== null && (ver === null || ver.archs.length === 1 && ver.archs[0] === archiveInfo.abi)) {
            return archiveInfo.versionName + " (" + archiveInfo.abi + ((archiveInfo.isBeta ? ", beta" : "") + ")") + suffix
        }
        if (code === playScreen.playVerChannel.latestVersionCode)
            return playScreen.playVerChannel.latestVersion + (playVerChannel.latestVersionIsBeta ? " (beta)" : "") + suffix
        if (ver !== null) {
            const profile = profileManager.activeProfile
            return qsTr("%1  (%2, %3)").arg(ver.versionName).arg(code).arg(profile.arch.length ? profile.arch : ver.archs.join(", ")) + suffix
        }
    }

    function getDisplayedVersionName() {
        const profile = profileManager.activeProfile
        if (profile.versionType === ProfileInfo.LATEST_GOOGLE_PLAY)
            return getDisplayedNameForCode(launcherLatestVersionscode()) || ("Unknown (" + launcherLatestVersionscode() + ")")
        if (profile.versionType === ProfileInfo.LOCKED_CODE)
            return getDisplayedNameForCode(profile.versionCode) || ((profile.versionDirName ? profile.versionDirName : "Unknown") + " (" + profile.versionCode + ")")
        if (profile.versionType === ProfileInfo.LOCKED_NAME)
            return profile.versionDirName || "Unknown Version"
        return "Unknown"
    }

    function getDownloadVersionCode() {
        const profile = profileManager.activeProfile
        if (profile.versionType === ProfileInfo.LATEST_GOOGLE_PLAY)
            return launcherLatestVersionscode()
        if (profile.versionType === ProfileInfo.LOCKED_CODE)
            return profile.versionCode
        return null
    }

    function getCurrentGameDir(profile) {
        if (profile.versionType === ProfileInfo.LATEST_GOOGLE_PLAY)
            return versionManager.getDirectoryFor(versionManager.versions.get(launcherLatestVersionscode()))
        if (profile.versionType === ProfileInfo.LOCKED_CODE)
            return versionManager.getDirectoryFor(versionManager.versions.get(profile.versionCode))
        if (profile.versionType === ProfileInfo.LOCKED_NAME)
            return versionManager.getDirectoryFor(profile.versionDirName)
        return null
    }

    // Tests if it really works
    function checkLauncherLatestSupport() {
        const latestCode = launcherLatestVersionscode()
        return versionManager.availableArchivalVersions.length === 0 || launcherSettings.showUnsupported || (launcherSettings.showUnverified || findArchivalVersion(latestCode) !== null || checkRollForward(latestCode))
    }

    function checkRollForward(code) {
        return versionManager.archivalVersions.rollforwardVersionRange.some(range => range.minVersionCode <= code && code <= range.maxVersionCode)
    }

    // Tests for raw Google Play latest (previous default, always true)
    function checkGooglePlayLatestSupport() {
        if (googleLoginHelper.account === null) {
            return false;
        }
        if (versionManager.availableArchivalVersions.length === 0) {
            console.log("Bug errata 1")
            playScreen.warnMessage = qsTr("mcpelauncher-versiondb not loaded. Cannot check Minecraft version compatibility.")
            playScreen.warnUrl = ""
            return true
        }

        if (launcherSettings.showUnsupported || versionManager.availableArchivalVersions.length === 0) {
            console.log("Bug errata 2")
            return true
        }

        // Handle latest is beta, beta isn't enabled
        if (playVerChannel.latestVersionIsBeta && !launcherSettings.showBetaVersions) {
            playScreen.warnMessage = qsTr("Latest Minecraft Version %1 is a beta version, which is hidden by default.").arg(playVerChannel.latestVersion + (playVerChannel.latestVersionIsBeta ? " (beta)" : ""))
            playScreen.warnUrl = "https://github.com/minecraft-linux/mcpelauncher-manifest/issues/797"
            return false
        }

        if (launcherSettings.showUnverified) {
            console.log("Bug errata 3")
            return true
        }

        if (checkRollForward(playVerChannel.latestVersionCode))
            return true

        const archiveInfo = findArchivalVersion(playVerChannel.latestVersionCode)
        if (archiveInfo !== null) {
            if (playVerChannel.latestVersionIsBeta && (launcherSettings.showBetaVersions || launcherSettings.showUnsupported) || !archiveInfo.isBeta) {
                if (googleLoginHelper.getAbis(launcherSettings.showUnsupported).includes(archiveInfo.abi)) {
                    playScreen.warnMessage = ""
                    playScreen.warnUrl = ""
                    return true
                }
            }
        }

        playScreen.warnMessage = qsTr("Compatibility for latest Minecraft version %1 is unknown. Support for new Minecraft versions is a feature request.").arg(playVerChannel.latestVersion + (playVerChannel.latestVersionIsBeta ? " (beta)" : ""))
        playScreen.warnUrl = "https://github.com/minecraft-linux/mcpelauncher-manifest/issues/797"
        return false
    }

    function checkSupport() {
        if(pbutton.isXodus) {
            return true;
        }
        const profile = profileManager.activeProfile

        if (profile.versionType === ProfileInfo.LATEST_GOOGLE_PLAY)
            return checkLauncherLatestSupport()

        if (profile.versionType === ProfileInfo.LOCKED_CODE) {
            const dver = versionManager.versions.get(profile.versionCode)
            if (dver && dver.archs.length > 0 && launcherSettings.showUnsupported)
                return true

            const ver = findArchivalVersion(profile.versionCode)
            if (ver !== null && (playVerChannel.latestVersionIsBeta && (launcherSettings.showBetaVersions || launcherSettings.showUnsupported) || !ver.isBeta)) {
                if (googleLoginHelper.getAbis(launcherSettings.showUnsupported).includes(ver.abi))
                    return true
            }

            return launcherSettings.showUnverified || launcherSettings.showUnsupported
        }

        if (profile.versionType === ProfileInfo.LOCKED_NAME)
            return launcherSettings.showUnsupported || launcherSettings.showUnverified && versionManager.checkSupport(profile.versionDirName)

        console.log("Failed")
        return false
    }

    function showLaunchError(message) {
        errorDialog.text = message.toString()
        errorDialog.open()
    }

    function launchGame() {
        const profile = profileManager.activeProfile

        if (gameLauncher.running) {
            showLaunchError("The game is already running.")
            return
        }

        gameLauncher.profile = profile

        const gameDir = getCurrentGameDir(profile)
        console.log("Game dir = " + gameDir)
        if (gameDir === null || gameDir.length <= 0) {
            showLaunchError("Could not find the game directory.")
            return
        }
        gameLauncher.gameDir = gameDir

        if (launcherSettings.startHideLauncher) {
            window.hide()
            application.setVisibleInDock(false)
        }

        gameLauncher.start(launcherSettings.disableGameLog, profile.arch, !launcherSettings.trialMode)
    }
}
