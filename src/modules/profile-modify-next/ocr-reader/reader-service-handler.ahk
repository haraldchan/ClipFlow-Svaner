class ReaderServiceHandler {
    static imgExt := ["jpg", "jpeg", "gif", "png", "tiff", "bmp", "ico"]

    static portsWithMakers := OrderedMap(
        "8010", "雄帝",
        "90", "文通",
        "17181", "科蓝",
        "17182", "科蓝",
    )

    static getGuestType(typeCode, nationalityArea := '') {
        switch (typeCode) {
            case '100':
                return '内地旅客'
            case '200':
                return nationalityArea == 'CHN' ? '内地旅客' : '港澳台旅客'
            case '300':
                return '国外旅客'
            default:
                return ''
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

    static tempPicDir := Map(
        "8010", A_Desktop,
        "90", "",
        "17181", "",
        "17182", "",
    )

    __New() {
        ReaderServiceHandler.portsWithMakers.default := ""
        this.port := signal("")
        this.maker := ""
        this.ws := ""
        this.currentMessage := signal("", { forceUpdate: true })
    }

    connect(port) {
        return WebSocket(
            "ws://127.0.0.1:" port, {
                Message: (self, data) => this.onMessageCallback(data),
                Open: (*) => this.onOpenCallback(port),
                Close: (*) => this.onCloseCallback(),
            },
        )
    }

    onMessageCallback(rawData) {
        if (rawData.includes("name")) {
            this.showParsedProfileDetails(rawData)
        }
        else {
            picBase64 := JSON.parse(rawData, , false).data
            WSMessageParser.base64ToFile(
                StrReplace(picBase64, WSMessageParser.b64Prefix, ""),
                Format("{}\xiongdi-save-white.jpg", ReaderServiceHandler.tempPicDir[this.port.value])
            )
        }
    }

    showParsedProfileDetails(rawData) {
        SetTimer(() => this.port.value == "8010" && this.ws.Send(JSON.stringify({ command: "saveWhite" })), -1)
        msg := JSON.parse(rawData, , false)

        if (msg.code == 1) {
            MsgBox(msg.message)
        }

        currentData := msg.data
        ; this might be a bug of the scanner drivers, lastname/firstname are mostly swapped, so it has to be this way.
        prevLast := currentData.lastName
        prevFirst := currentData.firstName
        currentData.firstName := prevLast
        currentData.lastName := prevFirst

        guestType := IsNumber(currentData.guestType)
            ? ReaderServiceHandler.getGuestType(currentData.guestType, currentData.HasOwnProp("nationalityArea") ? currentData.nationalityArea : "")
            : currentData.guestType

        incoming := Map(
            "identifier", "3ed542123e774d45203ff60175cb614e",
            "tsId", utils.newGuid(),
            "curPhoto", currentData.curPhoto,
            "name", currentData.HasOwnProp("name") ? currentData.name : "",
            "lastName", currentData.HasOwnProp("lastName") ? currentData.lastName : "",
            "firstName", currentData.HasOwnProp("firstName") ? currentData.firstName : "",
            "roomNum", "",
            "tel", "",
            "guestType", guestType,
            "region", guestType == '内地旅客' ? '中国' : PMN_FillIn.dict.regionISOalpha3[currentData.nationalityArea],
            "address", currentData.HasOwnProp("firstName") ? currentData.address : "",
            "cardNo", currentData.cardNo,
            "cardType", ReaderServiceHandler.groupedCardTypes[currentData.guestType][currentData.cardType],
            "gender", currentData.sex == '1' ? '男' : '女',
            "birthday", currentData.birthday,
            "guardianInfo", {}
        )

        SetTimer(() => WSMessageParser.savePics(incoming), -1)

        parsedProfile := match(incoming["guestType"], Map(
            "内地旅客", () => WSMessageParser.parseMainlandTraveler(incoming),
            "港澳台旅客", () => WSMessageParser.parseHkMoTwTraveler(incoming),
            "国外旅客", () => WSMessageParser.parseForeignTraveler(incoming)
        ))

        picPath := this.getOrigPath()
        if (!picPath) {
            MsgBox("扫描图片保存失败", POPUP_TITLE, "4096 T1.5 iconx")
        }

        ReadDetails(
            parsedProfile,
            picPath,
            ProfileModifyNext.switchDB.Bind(ProfileModifyNext),
            ObjBindMethod(ProfileModifyNext, "handleListUpdate")
        )
    }

    onOpenCallback(port) {
        this.port.set(port)
        this.maker := ReaderServiceHandler.portsWithMakers[port]
        ; TrayTip("已连接至 " port ":" ReaderServiceHandler.portsWithMakers[port])
    }

    onCloseCallback() {
        this.port.set("")
        this.maker := ""
        ; TrayTip("已断开连接")
    }

    findService(definPort := "") {
        if (definPort) {
            return this.connect(definPort)
        }

        for (port, maker in ReaderServiceHandler.portsWithMakers) {
            ws := this.connect(port)
            if (this.port.value) {
                this.ws := ws
                return ws
            }
        }

        this.port.set(0)
    }

    getOrigPath() {
        switch (this.port.value) {
            case "8010": ; xiongdi
                loop {
                    if (FileExist(savedPic := ReaderServiceHandler.tempPicDir "\xiongdi-save-white.jpg")) {
                        return savedPic
                    }
                    Sleep(1000)

                    if (A_Index > 5) {
                        return false
                    }
                }

            case "90": ; wintone
                dir := "C:\images"
                ; find correct card name
                
            default: ; KL
                dir := "xx" ; TODO: add correct dir
                imgList := []
                loop files (dir "\*") {
                    if (!ReaderServiceHandler.imgExt.find(e => e == A_LoopFileExt)) {
                        continue
                    }
                    imgList.Push({ timeModified: A_LoopFileTimeModified, fullPath: A_LoopFileFullPath })
                }

                return imgList.sort((a, b) => b.timeModified - a.timeModified)[1].fullPath
        }
    }
}