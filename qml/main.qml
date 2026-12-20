import QtQuick.Controls.Fusion
import QtQuick
import QtQuick.Window
import QtQuick.Dialogs
import QtQuick.Controls
import Qt.labs.platform
import io.mrarm.mcpelauncher 1.0

Window {
    id: window
    visible: true
    width: 640
    height: 480
    title: qsTr("Minecraft Launcher for linux and macOS")
    color: "#333333"
    property bool hasUpdate: false
    property bool hasAskedForKey: false
    property string updateDownloadUrl: ""
    property bool isVersionsInitialized: false
    property string currentGameDataDir: ""
    property XHelper xhelper: XHelper {}

    StackView {
        id: stackView
        anchors.fill: parent
    }

    GoogleLoginHelper {
        id: googleLoginHelperInstance
        includeIncompatible: launcherSettings.showUnsupported
        singleArch: launcherSettings.singleArch
        chromeOS: launcherSettings.chromeOSMode || launcherSettings.trialMode
    }

    function mergeVersions(versions, extraVersions) {
        for (var i = 0; i < extraVersions.length; i++) {
            var extra = extraVersions[i];
            var found = false;

            for (var j = 0; j < versions.length; j++) {
                var v = versions[j];
                if (v.versionCode === extra.versionCode &&
                    v.abi === extra.abi) {
                    found = true;
                    break;
                }
            }

            if (!found)
                versions.unshift(extra);
        }

        return versions;
    }

    function updateAvailableArchivalVersions() {
        versionManagerInstance.availableArchivalVersions = mergeVersions(versionManagerInstance._archival.slice(), versionManagerInstance.extraVersions);
    }

    VersionManager {
        id: versionManagerInstance
        property var extraVersions: [];
        property var _archival: []
        property var availableArchivalVersions: []

        function setExtraVersions(extraVersions) {
            if(SAFE_MODE) {
                return;
            }
            versionManagerInstance.extraVersions = extraVersions;
            updateAvailableArchivalVersions();
        }

        Component.onCompleted: {
            versionManagerInstance._archival = versionManagerInstance.archivalVersions.versions.slice();
            updateAvailableArchivalVersions();
        }
    }

    Connections {
        target: versionManagerInstance.archivalVersions
        onVersionsChanged: {
            versionManagerInstance._archival = versionManagerInstance.archivalVersions.versions.slice();
            updateAvailableArchivalVersions();
        }
    }

    ProfileManager {
        id: profileManagerInstance
    }

    GamepadTool {
        id: gamepadTool
    }

    Component {
        id: panelLogin
        LoginScreen {
            googleLoginHelper: googleLoginHelperInstance
            versionManager: versionManagerInstance
            xhelper: window.xhelper
            onFinished: stackView.replace(panelMain)
        }
    }

    GooglePlayApi {
        id: playApiInstance
        login: googleLoginHelperInstance

        property string googleLoginError: ""

        onAppInfoReceived: function (app, det) {
            playApiInstance.googleLoginError = ""
        }

        onInitError: function (err) {
            playApiInstance.googleLoginError = qsTr("<b>Cannot initialize Google Play Access</b>, Details:<br/>%1").arg(err)
        }

        onAppInfoFailed: function (app, err) {
            playApiInstance.googleLoginError = qsTr("<b>Cannot Access App Details</b> (%1), Details:<br/>%2").arg(app).arg(err)
        }
    }

    GoogleVersionChannel {
        id: playVerChannelInstance
        playApi: playApiInstance
        trialMode: launcherSettings.trialMode
    }

    Component {
        id: panelMain
        MainNavigation {
            xhelper: window.xhelper
        }
    }

    Component {
        id: panelError
        UnsupportedScreen {
            googleLoginHelper: googleLoginHelperInstance
            onFinished: defaultnext()
        }
    }

    Component {
        id: panelUnlock
        UnlockScreen {
            onFinished: {
                next()
            }
        }
    }

    Component {
        id: panelSafeMode
        ErrorScreen {
            message: qsTr("UI Crashed :(<br/>Switched to safe mode with limited features<br/>A stack trace might have been written to your console")
            confirm: qsTr("Continue")
            onFinished: {
                next()
            }
        }
    }

    Component {
        id: panelChangelog
        ChangelogScreen {
            onFinished: {
                launcherSettings.lastVersion = LAUNCHER_VERSION_CODE
                next()
            }
        }
    }

    LauncherSettings {
        id: launcherSettings
    }

    MessageDialog {
        id: playDownloadError
        title: qsTr("Connecting to Google Play failed")
    }

    MessageDialog {
        id: errorDialog
        title: qsTr("Launcher Error")
    }

    TroubleshooterWindow {
        id: troubleshooterWindow
        googleLoginHelper: googleLoginHelperInstance
        playVerChannel: playVerChannelInstance
        playApi: playApiInstance
        modality: Qt.ApplicationModal
    }

    GoogleTosApprovalWindow {
        id: googleTosApprovalWindow
        onDone: function (approved, marketing) {
            playApiInstance.setTosApproved(approved, marketing)
        }
    }

    MessageDialog {
        id: corruptedInstallDialog
        title: qsTr("Unsupported Minecraft Version")
        text: qsTr("The Minecraft Version you are trying to run is unsupported.<br/><b>if you wanted to play a new Release please wait patiently for an update,<br/>please choose a compatible version from the profile Editor</b>")
    }

    GameLauncher {
        id: gameLauncher

        property var pendingFiles: []

        onLaunchFailed: {
            exited()
            showLaunchError(qsTr("Could not execute the game launcher. Please make sure it's dependencies are properly installed.<br><a href=\"%1\">Click here for more information Linux</a>").arg("https://github.com/minecraft-linux/mcpelauncher-manifest/issues/796"))
        }
        onStateChanged: {
            if (!running) {
                exited()
            }
            if (crashed) {
                application.setVisibleInDock(true)
            }
            importFiles()
        }
        onFileStarted: {
            importFiles()
        }

        onCorruptedInstall: {
            corruptedInstallDialog.open()
        }
        function exited() {
            application.setVisibleInDock(true)
            window.show()
        }
        function importFiles() {
            if (running) {
                if (pendingFiles.length > 0) {
                    var file = pendingFiles.shift()
                    startFile(file)
                }
            }
        }

        Component.onCompleted: {
            GamepadManager.gameRunning = Qt.binding(function() {
                return gameLauncher.running
            });
        }
    }

    MessageDialog {
        id: closeRunningDialog
        title: qsTr("Game is running")
        text: qsTr("Minecraft is currently running. Would you like to forcibly close it?\nHint: Press ignore to just close the Launcher UI")
        buttons: MessageDialog.Ignore | MessageDialog.Yes | MessageDialog.No
        modality: Qt.ApplicationModal

        onYesClicked: {
            gameLauncher.kill()
            application.quit()
        }

        onIgnoreClicked: {
            if (window.visible) {
                window.hide()
            }
        }
    }

    MessageDialog {
        id: restartDialog
        title: qsTr("Please restart")
        text: qsTr("Update finished, please restart the AppImage")
    }

    UpdateChecker {
        id: updateChecker

        onUpdateAvailable: {
            window.hasUpdate = true
            window.updateDownloadUrl = downloadUrl
        }
        onRequestRestart: {
            restartDialog.open()
        }
    }

    Connections {
        target: googleLoginHelperInstance
        function onLoginError(err) {
            playDownloadError.text = qsTr("The Launcher failed to sign you in\nPlease login again\n%1").arg(err)
            playDownloadError.open()
        }
    }

    Connections {
        target: window
        function onClosing(close) {
            if (gameLauncher.running) {
                close.accepted = false
                closeRunningDialog.open()
            } else {
                application.quit()
            }
        }
    }

    Connections {
        target: application
        function onClosing(close) {
            if (gameLauncher.running) {
                close.accepted = false
                closeRunningDialog.open()
            }
        }
    }

    Shortcut {
        sequence: StandardKey.Quit
        onActivated: {
            if (gameLauncher.running) {
                closeRunningDialog.open()
            } else {
                application.quit()
            }
        }
    }

    Shortcut {
        sequence: StandardKey.Close
        onActivated: {
            window.close()
        }
    }

    function needsToLogIn() {
        return (googleLoginHelperInstance.account == null && !googleLoginHelperInstance.hasEncryptedCredentials && versionManagerInstance.versions.size === 0) && Object.keys(window.xhelper.loginCache).length === 0
    }

    Component.onCompleted: {
        if (launcherSettings.checkForUpdates) {
            updateChecker.checkForUpdates()
        }
        versionManagerInstance.archivalVersions.versionsChanged.connect(function () {
            isVersionsInitialized = true
            console.log("Versionslist initialized")
        })
        versionManagerInstance.downloadLists(googleLoginHelperInstance.getAbis(true), launcherSettings.versionsFeedBaseUrl)
        if (SAFE_MODE) {
            stackView.push(panelSafeMode)
        } else if (LAUNCHER_CHANGE_LOG.length !== 0 && launcherSettings.lastVersion < LAUNCHER_VERSION_CODE) {
            stackView.push(panelChangelog)
        } else {
            next()
        }
    }

    function next() {
        if (!googleLoginHelperInstance.isSupported()) {
            stackView.push(panelError)
        } else if (googleLoginHelperInstance.hasEncryptedCredentials && !hasAskedForKey) {
            hasAskedForKey = true
            stackView.push(panelUnlock)
        } else {
            defaultnext()
        }
    }

    function defaultnext() {
        if (needsToLogIn()) {
            stackView.push(panelLogin)
        } else {
            stackView.push(panelMain)
        }
    }

    function showLaunchError(message) {
        errorDialog.text = message
        errorDialog.open()
    }

    function getCurrentGameDataDir() {
        if (window.currentGameDataDir && window.currentGameDataDir.length > 0) {
            return window.currentGameDataDir
        }
        return launcherSettings.gameDataDir
    }
}
