; schema
#Include schema\guest-profile.ahk
; parsers
#Include parsers\ws-message-formatter.ahk
#Include parsers\psb-sheet-exporter.ahk
#Include parsers\ocr-result-parser.ahk
#Include parsers\passport-mrz.ahk
; components
#Include components\pmn-app.ahk
#Include components\guest-profile-list.ahk
#Include components\guest-profile-details.ahk
#Include components\sent-posts.ahk
#Include components\settings.ahk
#Include components\offline-controls.ahk
#Include components\read-details.ahk
#Include components\ws-native-reader.ahk
; macros
#Include macros\fill-in.ahk
#Include macros\fill-psb.ahk
#Include macros\waterfall.ahk
; ws handler
#Include ws-handler\reader-service-handler.ahk


class ProfileModifyNext {
    static name := "ProfileModifyNext"
    static title := "Flow Mode - " . this.name
    static popupTitle := "ClipFlow - " . this.name
    static identifier := "04047fce826f48f751891b4721f7ac70" ; MD5 hash: ProfileModifyNext
    static usingDB := signal("uncDB")
    /**
     * @type {Datebase}
     */
    static db := ""

    static USE(App) {
        sqliteConfig := CONFIG.read("sqliteConfig")

        this.uncDB := {
            name: "uncDB",
            dbPath: sqliteConfig["dbPath"],
            retentionDays: sqliteConfig["retentionDays"]
        }

        this.localDB := {
            name: "localDB",
            dbPath: "c:\ClipFlow\db\GuestProfilesDB\guests.sqlite",
            retentionDays: sqliteConfig["retentionDays"]
        }

        ; initialize db
        if (FileExist(this.uncDB.dbPath.replace("\guests.sqlite"))) {
            this.db := Datebase(this.uncDB)
        }
        else {
            DirCreate("c:\ClipFlow\db\GuestProfilesDB")

            this.db := Datebase(this.localDB)
            this.usingDB.set("localDB")
        }
        effect(this.usingDB, newUsingDB => (
            this.db.close(),
            !FileExist(this.%newUsingDB%.dbPath) && DirCreate("c:\ClipFlow\db\GuestProfilesDB"),
            this.db := Datebase(this.%newUsingDB%)
        ))

        ; create backup
        if (FileExist(sqliteConfig["dbPath"])) {
            FileCopy(sqliteConfig["dbPath"], sqliteConfig["backupDir"] . "\guests_backup.sqlite", true)
        }

        ; add ws message listener
        clbListeners.addListener({
            description: "离线证件读取",
            isOn: true,
            type: "module",
            callback: (*) => WSMessageParser.capture(WSMessageParser.identifier)
        })

        ; mount module component
        PMN_App(App, this.title, this.switchDB.Bind(this), this.identifier)

        ; init ocr
        this.enableDropFiles(App)
    }

    /**
     * @returns {Datebase} 
     */
    static switchDB() {
        if (this.usingDB.value == "uncDB" && !FileExist(this.uncDB.dbPath)) {
            DirCreate("c:\ClipFlow\db\GuestProfilesDB")
            this.usingDB.set("localDB")
        }

        return this.db
    }

    static enableDropFiles(App) {
        ; allow msg through uipi
        DllCall('ChangeWindowMessageFilter', 'UInt', WM_DROPFILES := 0x0233, 'UInt', MSGFLT_ADD := 1)
        DllCall('ChangeWindowMessageFilter', 'UInt', WM_COPYDATA := 0x004A, 'UInt', MSGFLT_ADD)
        DllCall('ChangeWindowMessageFilter', 'UInt', 0x0049, 'UInt', MSGFLT_ADD)

        App.gui.OnEvent("DropFiles", ObjBindMethod(this, "showOcrResult"))
    }

    static showOcrResult(gui := "", guiCtrl := "", files := "", x := "", y := "") {
        if (files.Length > 1) {
            files.Pop()
        }

        SplitPath(files[1], , , &ext)
        if (!["jpg", "jpeg", "gif", "png", "tiff", "bmp", "ico"].find(e => e == ext.toLower())) {
            Msgbox("不支持此文件格式", POPUP_TITLE, "4096 T1 icon!")
            return
        }

        img := files[1]
        guestProfile := OcrResultParser.parse(img)
        rawText := guestProfile.rawText

        if (guestProfile is Error) {
            MsgBox("无法正确识别此证件图片，请目视补全信息", POPUP_TITLE, "T2 4096 icon!")
            switch (guestProfile.guestType) {
                case "内地旅客":
                    guestProfile := ProfileMainlandMap
                case "港澳台旅客":
                    guestProfile := ProfileHkMoTwMap
                case "国外旅客":
                    guestProfile := ProfileAbroadMap
                default:
                    guestProfile := ProfileMainlandMap
            }
            guestProfile["regTime"] := A_Now
            guestProfile["tsId"] := utils.newGuid()
            guestProfile.rawText := rawText
        }
        else if (!guestProfile) {
            MsgBox("非证件图片。", POPUP_TITLE, "T2 4096 icon!")
            return
        }

        ReadDetails(guestProfile, files[1], this.switchDB.Bind(this))
    }

    static copyIdPic(picPath, guestName, roomNum := "") {
        SplitPath(picPath,,, &ext)
        saveFilename := Format(
            "{}{}",
            roomNum ? roomNum "-" : "",
            guestName
        )
        saveFolder := Format(
            "{1}\{2} {3}",
            ProfileModifyNext.usingDB.value == "uncDB" ? WSMessageParser.uncPicFolder : WSMessageParser.localPicFolder,
            FormatTime(A_Now, "yyyy-MM-dd"),
            saveFilename
        )
        DirCreate(saveFolder)
        FileCopy(picPath, saveFolder "\" saveFilename "." ext, true)
    }
}