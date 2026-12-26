class ReaderServiceHandler {
    static imgExt := ["jpg", "jpeg", "gif", "png", "tiff", "bmp", "ico"]

    static portsWithMakers := OrderedMap(
        "8010", "雄帝",
        "90", "文通",
        "17181", "科蓝",
        "17182", "科蓝",
        0, ""
    )

    static getGuestType(typeCode, nationalityArea := "") {
        switch (typeCode) {
            case "100":
                return "内地旅客"
            case "200":
                return nationalityArea == "CHN" ? "内地旅客" : "港澳台旅客"
            case "300":
                return "国外旅客"
            default:
                return ""
        }
    }

    static groupedCardTypes := Map(
        "内地旅客", Map(
            "11", "身份证",
            "93", "国内护照",
            "95", "港澳通行证",
        ),
        "港澳台旅客", Map(
            "60", "港澳居民来往内地通行证",
            "16", "台湾居民来往大陆通行证",
            "56", "港澳居民来往内地通行证（非中国籍）",
            "55", "港澳台居民居住证",
        ),
        "国外旅客", Map(
            "14", "普通护照",
            "34", "外国人永久居留证"
        )
    )

    static getOrigPath(port) {
        switch (port) {
            case "8010": ; xiongdi
                loop {
                    if (FileExist(savedPic := A_Temp "\xiongdi-save-white.jpg")) {
                        return savedPic
                    }
                    Sleep(1000)

                    if (A_Index > 5) {
                        return false
                    }
                }

            case "90": ; wintone
                return CONFIG.read(["ocr-reader", "wt-save-dir"])

            default: ; KL
                imgList := []
                loop files, CONFIG.read(["ocr-reader", "kl-save-dir"]) "\*.*" {
                    if (!ReaderServiceHandler.imgExt.find(e => e == A_LoopFileExt)) {
                        continue
                    }
                    imgList.Push({ timeModified: A_LoopFileTimeModified, fullPath: A_LoopFileFullPath })
                }

                return imgList.sort((a, b) => b.timeModified - a.timeModified)[1].fullPath
        }
    }

    __New() {
        ReaderServiceHandler.portsWithMakers.default := ""
        this.port := signal(0)
        this.maker := computed(this.port, curPort => ReaderServiceHandler.portsWithMakers[curPort])
        this.isConnected := signal("disconnected")

        this.ws := ""
        this.isFindingService := false
    }

    connect(port) {
        return ReaderWebSocket("ws://127.0.0.1:" port, this)
    }

    findService(definedPort := "") {
        this.isFindingService := true

        ; Disconnect previous socket
        oldWs := this.ws
        this.ws := ""

        if (oldWs) {
            oldWs.WsClose()
        }

        this.isConnected.set("connecting")

        iter := definedPort
            ? Map(definedPort, ReaderServiceHandler.portsWithMakers[definedPort])
            : ReaderServiceHandler.portsWithMakers

        for (port, maker in iter) {
            if (port == 0) {
                break
            }

            this.port.set(port)

            try {
                ws := this.connect(port)
            }
            catch as err {
                OutputDebug("Reader service " port ": " err.Message)
                continue
            }

            this.ws := ws
            this.isFindingService := false
            this.isConnected.set("connected")

            CONFIG.write(["ocr-reader", "defined-port"], this.port.value)
            return
        }

        this.isFindingService := false
        CONFIG.write(["ocr-reader", "defined-port"], "")
        this.isConnected.set("disconnected")
    }

    onMessageCallback(rawData) {
        if (rawData.includes("name")) {
            parsedProfile := this.showParsedProfileDetails(rawData)
            parsedProfile["regTime"] := A_Now

            picPath := ReaderServiceHandler.getOrigPath(this.port.value)
            if (!picPath) {
                MsgBox("扫描图片保存失败", POPUP_TITLE, "4096 T1.5 iconx")
            }
            else if (this.port.value == "90" && parsedProfile["idType"] == "身份证") {
                picPath := IMAGES["no-avatar.png"]
            }

            if (CONFIG.read(["ocr-reader", "ocr-verification"]) == true && parsedProfile["guestType"] != "内地旅客") {
                ocrProfile := OcrResultParser.parse(picPath)
                if (ocrProfile is Error) {
                    MsgBox("无法正确识别此证件图片，请目视核对信息", POPUP_TITLE, "T2 4096 icon!")
                }
            }

            ReadDetails(
                parsedProfile,
                picPath,
                ProfileModifyNext.switchDB.Bind(ProfileModifyNext),
                ObjBindMethod(ProfileModifyNext, "handleListUpdate"),
                (IsSet(ocrProfile) && !(ocrProfile is Error)) && ocrProfile
            )
        }
        else {
            if (this.port.value != "8010") {
                return
            }
            ; save white pic (xiongdi)
            tempWhitePic := A_Temp "\xiongdi-save-white.jpg", A_Temp
            picBase64 := JSON.parse(rawData, , false).data
            WSMessageParser.base64ToFile(StrReplace(picBase64, WSMessageParser.b64Prefix, ""), tempWhitePic)

            ; rotate pic to upward
            guestProfile := OcrResultParser.parse(tempWhitePic)
            if (guestProfile is Error) {
                tempWhitePic := ""
            }

        }
    }

    showParsedProfileDetails(rawData) {
        msg := JSON.parse(rawData, , false)
        if (msg is Error) {
            throw msg
        }

        if (msg.code == 1) {
            MsgBox(msg.message)
            return
        }


        currentData := msg.data
        if (currentData.guestType !== "100") {
            ; this might be a bug of the scanner drivers, lastname/firstname are mostly swapped, so it has to be this way.
            prevLast := currentData.lastName
            prevFirst := currentData.firstName
            currentData.firstName := prevLast
            currentData.lastName := prevFirst
        }

        guestType := IsNumber(currentData.guestType)
            ? ReaderServiceHandler.getGuestType(currentData.guestType, currentData.HasOwnProp("nationalityArea") ? currentData.nationalityArea : "")
            : currentData.guestType

        incoming := {
            identifier: "3ed542123e774d45203ff60175cb614e",
            tsId: utils.newGuid(),
            curPhoto: currentData.curPhoto,
            name: currentData.HasOwnProp("name") ? currentData.name : "",
            roomNum: "",
            tel: "",
            guestType: guestType,
            region: guestType == "内地旅客" ? "中国" : PMN_FillIn.dict.regionISOalpha3[currentData.nationalityArea],
            address: currentData.HasOwnProp("address") ? currentData.address : "",
            cardNo: currentData.cardNo,
            cardType: ReaderServiceHandler.groupedCardTypes[guestType][currentData.cardType],
            gender: currentData.sex == "1" ? "男" : "女",
            birthday: currentData.birthday,
            guardianInfo: {}
        }

        if (guestType !== "内地旅客") {
            incoming.lastName := currentData.HasOwnProp("lastName") ? currentData.lastName : ""
            incoming.firstName := currentData.HasOwnProp("firstName") ? currentData.firstName : ""
        }

        SetTimer(() => WSMessageParser.savePics(incoming), -1)

        parsedProfile := match(incoming.guestType, Map(
            "内地旅客", () => WSMessageParser.parseMainlandTraveler(incoming),
            "港澳台旅客", () => WSMessageParser.parseHkMoTwTraveler(incoming),
            "国外旅客", () => WSMessageParser.parseForeignTraveler(incoming)
        ))

        return JSON.parse(parsedProfile)
    }

    onOpenCallback(port) {
        this.port.set(port)
        this.isConnected.set("connected")
    }

    onSocketClose(ws, err) {
        ; Ignore callbacks from an old connection
        if (this.ws != ws) {
            return
        }

        this.ws := ""

        if (!this.isFindingService) {
            this.isConnected.set("disconnected")
        }
    }
}

class ReaderWebSocket extends WebSockets.Client {
    handler := ""

    __New(url, handler) {
        this.handler := handler
        super.__New(url)
    }

    send(data) {
        this.SendText(data)
    }

    onMessage(data) {
        ; msgbox("ReaderWebSocket: onMessage received")
        this.handler.onMessageCallback(data)
    }

    onClose(err) {
        ; msgbox("ReaderWebSocket: onClose, err=" err)
        super.onClose(err)
        this.handler.onSocketClose(this, err)
    }

    onRead(err) {
        ; msgbox("ReaderWebSocket: onRead fired, err=" err)
        try {
            super.onRead(err)
        }
        catch as e {
            ; msgbox("ReaderWebSocket: onRead exception: " e.Message)
            throw e
        }
    }
}