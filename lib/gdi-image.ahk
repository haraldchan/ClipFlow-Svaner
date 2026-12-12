
class GdiImage {
    static token := 0
    static hModule := 0
    static initialized := false

    ; ==========================================
    ; Lifecycle
    ; ==========================================

    __New() {
        this.Startup()
    }

    __Delete() {
        ; GDI+ is shared. Do not shut it down per instance.
    }

    static Init() {
        this.Startup()
    }

    static Startup() {
        if this.initialized
            return

        if !this.hModule {
            this.hModule := DllCall(
                "Kernel32\LoadLibraryW",
                "WStr", "gdiplus.dll",
                "Ptr"
            )
        }

        if !this.hModule
            throw Error("Failed to load gdiplus.dll")

        si := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
        NumPut("UInt", 1, si, 0)

        token := 0

        status := DllCall(
            "gdiplus\GdiplusStartup",
            "UPtr*", &token,
            "Ptr", si,
            "Ptr", 0,
            "UInt"
        )

        if status != 0 {
            DllCall("Kernel32\FreeLibrary", "Ptr", this.hModule)
            this.hModule := 0
            throw Error("GdiplusStartup failed: " status)
        }

        this.token := token
        this.initialized := true
    }

    static Shutdown() {
        if !this.initialized || !this.token
            return

        token := this.token
        hModule := this.hModule

        ; Clear state before shutdown.
        this.token := 0
        this.hModule := 0
        this.initialized := false

        try {
            DllCall(
                "gdiplus\GdiplusShutdown",
                "UPtr", token
            )
        } finally {
            if hModule
                DllCall("Kernel32\FreeLibrary", "Ptr", hModule)
        }
    }

    static CheckStatus(status, api) {
        if status != 0
            throw Error(api " failed. GDI+ status: " status)
    }

    ; ==========================================
    ; General helpers
    ; ==========================================

    static Load(path) {
        this.Startup()

        img := 0

        status := DllCall(
            "gdiplus\GdipLoadImageFromFile",
            "WStr", path,
            "Ptr*", &img,
            "UInt"
        )

        this.CheckStatus(status, "GdipLoadImageFromFile")

        return img
    }

    static GetDimensions(img) {
        width := 0
        height := 0

        status := DllCall(
            "gdiplus\GdipGetImageWidth",
            "Ptr", img,
            "UInt*", &width,
            "UInt"
        )
        this.CheckStatus(status, "GdipGetImageWidth")

        status := DllCall(
            "gdiplus\GdipGetImageHeight",
            "Ptr", img,
            "UInt*", &height,
            "UInt"
        )
        this.CheckStatus(status, "GdipGetImageHeight")

        return {width: width, height: height}
    }

    static GuidBuffer(guid) {
        buf := Buffer(16, 0)

        hr := DllCall(
            "Ole32\CLSIDFromString",
            "WStr", "{" guid "}",
            "Ptr", buf,
            "Int"
        )

        if hr != 0
            throw Error("CLSIDFromString failed: " hr)

        return buf
    }

    static GetEncoder(ext) {
        static encoders := Map(
            "png",  "557CF406-1A04-11D3-9A73-0000F81EF32E",
            "jpg",  "557CF401-1A04-11D3-9A73-0000F81EF32E",
            "jpeg", "557CF401-1A04-11D3-9A73-0000F81EF32E",
            "bmp",  "557CF400-1A04-11D3-9A73-0000F81EF32E",
            "gif",  "557CF402-1A04-11D3-9A73-0000F81EF32E",
            "tif",  "557CF405-1A04-11D3-9A73-0000F81EF32E",
            "tiff", "557CF405-1A04-11D3-9A73-0000F81EF32E"
        )

        ext := StrLower(ext)

        if !encoders.Has(ext)
            throw Error("Unsupported image format: " ext)

        return this.GuidBuffer(encoders[ext])
    }

    static TempPath(outputPath) {
        SplitPath(outputPath, , , &ext)

        if ext = ""
            throw Error("Output path must have an extension.")

        ; Keep the actual extension last so the encoder is correct.
        return outputPath ".tmp." ext
    }

    static Save(img, outputPath) {
        SplitPath(outputPath, , , &ext)

        clsid := this.GetEncoder(ext)

        status := DllCall(
            "gdiplus\GdipSaveImageToFile",
            "Ptr", img,
            "WStr", outputPath,
            "Ptr", clsid,
            "Ptr", 0,
            "UInt"
        )

        this.CheckStatus(status, "GdipSaveImageToFile")
    }

    static ReplaceFile(tempPath, outputPath) {
        if !DllCall(
            "Kernel32\MoveFileExW",
            "WStr", tempPath,
            "WStr", outputPath,
            "UInt", 0x9, ; REPLACE_EXISTING | WRITE_THROUGH
            "Int"
        ) {
            throw Error("MoveFileExW failed: " A_LastError)
        }
    }

    static DeleteTemp(path) {
        if FileExist(path)
            DllCall("Kernel32\DeleteFileW", "WStr", path)
    }

    ; ==========================================
    ; EXIF orientation
    ; ==========================================

    static GetOrientation(img) {
        ; EXIF PropertyTagOrientation = 0x0112
        size := 0

        status := DllCall(
            "gdiplus\GdipGetPropertyItemSize",
            "Ptr", img,
            "UInt", 0x0112,
            "UInt*", &size,
            "UInt"
        )

        ; No orientation property.
        if status != 0 || size = 0
            return 1

        item := Buffer(size, 0)

        status := DllCall(
            "gdiplus\GdipGetPropertyItem",
            "Ptr", img,
            "UInt", 0x0112,
            "UInt", size,
            "Ptr", item,
            "UInt"
        )

        if status != 0
            return 1

        ; GDI+ PropertyItem:
        ; UINT id
        ; ULONG length
        ; WORD type
        ; VOID* value
        ;
        ; Pointer offset differs because of alignment.

        if NumGet(item, 8, "UShort") != 3
            return 1

        if NumGet(item, 4, "UInt") < 2
            return 1

        valueOffset := A_PtrSize = 8 ? 16 : 10

        valuePtr := NumGet(item, valueOffset, "Ptr")

        if !valuePtr
            return 1

        orientation := NumGet(valuePtr, 0, "UShort")

        return orientation >= 1 && orientation <= 8
            ? orientation
            : 1
    }

    static ApplyOrientation(img, orientation := 0) {
        if !orientation
            orientation := this.GetOrientation(img)

        ; EXIF orientation -> GDI+ RotateFlipType
        static transforms := Map(
            1, 0, ; Normal
            2, 4, ; Flip horizontal
            3, 2, ; Rotate 180
            4, 6, ; Flip vertical
            5, 5, ; Transpose
            6, 1, ; Rotate 90 clockwise
            7, 7, ; Transverse
            8, 3  ; Rotate 270 clockwise
        )

        if !transforms.Has(orientation)
            orientation := 1

        flipType := transforms[orientation]

        if flipType {
            status := DllCall(
                "gdiplus\GdipImageRotateFlip",
                "Ptr", img,
                "Int", flipType,
                "UInt"
            )

            this.CheckStatus(status, "GdipImageRotateFlip")
        }

        return orientation
    }

    static RemoveOrientation(img) {
        ; Remove EXIF orientation after physically transforming pixels.
        ; Ignore failure if the property does not exist.
        DllCall(
            "gdiplus\GdipRemovePropertyItem",
            "Ptr", img,
            "UInt", 0x0112,
            "UInt"
        )
    }

    ; ==========================================
    ; Manual rotation
    ; ==========================================

    static Rotate(inputPath, angle, outputPath := "", autoOrient := true) {
        this.Startup()

        if !InStr("|0|90|180|270|", "|" angle "|")
            throw Error("Angle must be 0, 90, 180 or 270.")

        if outputPath = ""
            outputPath := inputPath

        img := 0
        tempPath := this.TempPath(outputPath)

        try {
            this.DeleteTemp(tempPath)

            img := this.Load(inputPath)

            if autoOrient {
                orientation := this.GetOrientation(img)
                this.ApplyOrientation(img, orientation)
            }

            static rotations := Map(
                0, 0,
                90, 1,
                180, 2,
                270, 3
            )

            if angle != 0 {
                status := DllCall(
                    "gdiplus\GdipImageRotateFlip",
                    "Ptr", img,
                    "Int", rotations[angle],
                    "UInt"
                )

                this.CheckStatus(status, "GdipImageRotateFlip")
            }

            ; Pixels are now physically oriented.
            this.RemoveOrientation(img)

            this.Save(img, tempPath)

            DllCall("gdiplus\GdipDisposeImage", "Ptr", img)
            img := 0

            this.ReplaceFile(tempPath, outputPath)

            return outputPath

        } finally {
            if img
                DllCall("gdiplus\GdipDisposeImage", "Ptr", img)

            this.DeleteTemp(tempPath)
        }
    }

    ; ==========================================
    ; Image processing
    ; ==========================================

    static Process(
        inputPath,
        outputPath := "",
        grayscale := true,
        contrast := 1.25,
        threshold := 0,
        autoOrient := true
    ) {
        this.Startup()

        if outputPath = ""
            outputPath := inputPath

        if contrast <= 0
            throw Error("Contrast must be greater than zero.")

        if threshold < 0 || threshold > 1
            throw Error("Threshold must be between 0 and 1.")

        src := 0
        dst := 0
        graphics := 0
        attrs := 0

        tempPath := this.TempPath(outputPath)

        try {
            this.DeleteTemp(tempPath)

            ; Load image.
            src := this.Load(inputPath)

            ; Read EXIF before changing pixels.
            orientation := this.GetOrientation(src)

            ; Physically correct orientation.
            if autoOrient
                this.ApplyOrientation(src, orientation)

            dims := this.GetDimensions(src)
            width := dims.width
            height := dims.height

            ; Create destination bitmap.
            ; PixelFormat32bppARGB = 0x26200A
            status := DllCall(
                "gdiplus\GdipCreateBitmapFromScan0",
                "Int", width,
                "Int", height,
                "Int", 0,
                "UInt", 0x26200A,
                "Ptr", 0,
                "Ptr*", &dst,
                "UInt"
            )
            this.CheckStatus(status, "GdipCreateBitmapFromScan0")

            ; Create graphics context.
            status := DllCall(
                "gdiplus\GdipGetImageGraphicsContext",
                "Ptr", dst,
                "Ptr*", &graphics,
                "UInt"
            )
            this.CheckStatus(status, "GdipGetImageGraphicsContext")

            ; Create image attributes.
            status := DllCall(
                "gdiplus\GdipCreateImageAttributes",
                "Ptr*", &attrs,
                "UInt"
            )
            this.CheckStatus(status, "GdipCreateImageAttributes")

            ; ----------------------------------
            ; Color matrix
            ; ----------------------------------

            matrix := Buffer(100, 0)

            ; Contrast around midpoint 0.5.
            offset := (1 - contrast) / 2

            if grayscale {
                weights := [0.299, 0.587, 0.114]

                ; GDI+ matrix is indexed:
                ; input channel row, output channel column.
                Loop 3 {
                    r := A_Index - 1

                    Loop 3 {
                        c := A_Index - 1

                        NumPut(
                            "Float",
                            weights[r + 1] * contrast,
                            matrix,
                            (r * 5 + c) * 4
                        )
                    }
                }
            } else {
                ; RGB contrast only.
                Loop 3 {
                    i := A_Index - 1

                    NumPut(
                        "Float",
                        contrast,
                        matrix,
                        (i * 5 + i) * 4
                    )
                }
            }

            ; Preserve alpha: row 3, column 3.
            NumPut("Float", 1, matrix, 18 * 4)

            ; Contrast offset: fifth row, RGB columns.
            Loop 3 {
                i := A_Index - 1

                NumPut(
                    "Float",
                    offset,
                    matrix,
                    (20 + i) * 4
                )
            }

            ; Homogeneous component.
            NumPut("Float", 1, matrix, 24 * 4)

            status := DllCall(
                "gdiplus\GdipSetImageAttributesColorMatrix",
                "Ptr", attrs,
                "Int", 1, ; ColorAdjustTypeBitmap
                "Int", 1, ; Enable
                "Ptr", matrix,
                "Ptr", 0,
                "Int", 0, ; ColorMatrixFlagsDefault
                "UInt"
            )
            this.CheckStatus(status, "GdipSetImageAttributesColorMatrix")

            ; ----------------------------------
            ; Optional threshold
            ; ----------------------------------

            if threshold > 0 {
                status := DllCall(
                    "gdiplus\GdipSetImageAttributesThreshold",
                    "Ptr", attrs,
                    "Int", 1,
                    "Int", 1,
                    "Float", threshold,
                    "UInt"
                )
                this.CheckStatus(status, "GdipSetImageAttributesThreshold")
            }

            ; ----------------------------------
            ; Render adjusted image
            ; ----------------------------------

            status := DllCall(
                "gdiplus\GdipDrawImageRectRectI",
                "Ptr", graphics,
                "Ptr", src,

                ; Destination rectangle.
                "Int", 0,
                "Int", 0,
                "Int", width,
                "Int", height,

                ; Source rectangle.
                "Int", 0,
                "Int", 0,
                "Int", width,
                "Int", height,

                "Int", 2, ; UnitPixel
                "Ptr", attrs,
                "Ptr", 0,
                "Ptr", 0,
                "UInt"
            )
            this.CheckStatus(status, "GdipDrawImageRectRectI")

            ; Release graphics and attributes.
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", graphics)
            graphics := 0

            DllCall("gdiplus\GdipDisposeImageAttributes", "Ptr", attrs)
            attrs := 0

            ; Save using the output extension's encoder.
            this.Save(dst, tempPath)

            ; Release images before replacing output.
            DllCall("gdiplus\GdipDisposeImage", "Ptr", src)
            src := 0

            DllCall("gdiplus\GdipDisposeImage", "Ptr", dst)
            dst := 0

            this.ReplaceFile(tempPath, outputPath)

            return {
                path: outputPath,
                orientation: orientation,
                corrected: autoOrient && orientation != 1,
                width: width,
                height: height
            }

        } finally {
            if graphics
                DllCall("gdiplus\GdipDeleteGraphics", "Ptr", graphics)

            if attrs
                DllCall("gdiplus\GdipDisposeImageAttributes", "Ptr", attrs)

            if src
                DllCall("gdiplus\GdipDisposeImage", "Ptr", src)

            if dst
                DllCall("gdiplus\GdipDisposeImage", "Ptr", dst)

            this.DeleteTemp(tempPath)
        }
    }
}
