use AppleScript version "2.4"
use framework "Foundation"
use framework "AppKit"
use scripting additions

property parent : class "NSObject"
-- 脚本路径在 run 时根据应用包自身位置动态解析，便于在不同机器上部署
property genScript : ""
property editScript : ""
property mainWindow : missing value
property promptField : missing value
property refField : missing value
property previewView : missing value
property promptText : ""
property refPath : ""

on run
	-- 解析应用包资源目录（脚本放在 Contents/Resources/ 下）
	set appPath to POSIX path of (path to me)
	set resDir to appPath & "Contents/Resources/"
	set genScript to resDir & "hangzhale-image.sh"
	set editScript to resDir & "hangzhale-image-edit.sh"
	my buildWindow()
	mainWindow's makeKeyAndOrderFront:me
	set modalCode to current application's NSApp's runModalForWindow:mainWindow
	mainWindow's orderOut:me
	if modalCode is 0 then return
	
	if refPath is "" then
		set cmd to "/bin/zsh " & quoted form of genScript & " " & quoted form of promptText & " 2>&1"
	else
		set cmd to "/bin/zsh " & quoted form of editScript & " " & quoted form of refPath & " " & quoted form of promptText & " 2>&1"
	end if
	
	try
		display notification "正在生成图片，请稍候…" with title "夯炸了 Image2"
	end try
	
	try
		set outText to do shell script cmd
	on error errMsg number errNum
		my showAlert_("生成失败", errMsg)
		return
	end try
	
	set imagePath to ""
	repeat with oneLine in paragraphs of outText
		if oneLine contains "图片已保存: " then
			set p to offset of "图片已保存: " in oneLine
			set imagePath to text (p + 7) thru -1 of oneLine
		end if
	end repeat
	
	if imagePath is not "" then
		try
			do shell script "/usr/bin/open " & quoted form of imagePath
		end try
		my showAlert_("图片已生成", "已保存并打开：" & return & return & imagePath)
	else
		my showAlert_("调用完成", "没有找到图片路径，接口返回：" & return & return & outText)
	end if
end run

on buildWindow()
	set winRect to current application's NSMakeRect(0, 0, 700, 300)
	set mainWindow to current application's NSWindow's alloc()'s initWithContentRect:winRect styleMask:1 backing:2 defer:false
	mainWindow's setTitle:"夯炸了 Image2 生图"
	mainWindow's setReleasedWhenClosed:false
	
	set contentView to mainWindow's contentView()
	
	set promptLabel to current application's NSTextField's alloc()'s initWithFrame:(current application's NSMakeRect(20, 250, 660, 22))
	promptLabel's setStringValue:"图片要求："
	promptLabel's setBezeled:false
	promptLabel's setDrawsBackground:false
	promptLabel's setEditable:false
	promptLabel's setSelectable:false
	promptLabel's setFont:(current application's NSFont's systemFontOfSize:13)
	contentView's addSubview:promptLabel
	
	set promptField to current application's NSTextField's alloc()'s initWithFrame:(current application's NSMakeRect(20, 212, 660, 32))
	promptField's setPlaceholderString:"例如：把背景换成蓝天，保持人物不变"
	promptField's setFont:(current application's NSFont's systemFontOfSize:14)
	contentView's addSubview:promptField
	
	set refLabel to current application's NSTextField's alloc()'s initWithFrame:(current application's NSMakeRect(20, 178, 660, 22))
	refLabel's setStringValue:"参考图（可选；留空则直接生图）："
	refLabel's setBezeled:false
	refLabel's setDrawsBackground:false
	refLabel's setEditable:false
	refLabel's setSelectable:false
	refLabel's setFont:(current application's NSFont's systemFontOfSize:13)
	contentView's addSubview:refLabel
	
	set refField to current application's NSTextField's alloc()'s initWithFrame:(current application's NSMakeRect(20, 140, 470, 30))
	refField's setPlaceholderString:"可直接 ⌘V 粘贴图片，或粘贴路径"
	refField's setFont:(current application's NSFont's systemFontOfSize:13)
	contentView's addSubview:refField
	
	set chooseBtn to current application's NSButton's alloc()'s initWithFrame:(current application's NSMakeRect(500, 138, 180, 32))
	chooseBtn's setTitle:"选择参考图…"
	chooseBtn's setBezelStyle:1
	chooseBtn's setTarget:me
	chooseBtn's setAction:"chooseRef:"
	contentView's addSubview:chooseBtn
	
	set pasteBtn to current application's NSButton's alloc()'s initWithFrame:(current application's NSMakeRect(500, 100, 180, 32))
	pasteBtn's setTitle:"粘贴图片 (⌘V)"
	pasteBtn's setBezelStyle:1
	pasteBtn's setKeyEquivalent:"v"
	pasteBtn's setKeyEquivalentModifierMask:1048576
	pasteBtn's setTarget:me
	pasteBtn's setAction:"pasteImage:"
	contentView's addSubview:pasteBtn
	
	set clearBtn to current application's NSButton's alloc()'s initWithFrame:(current application's NSMakeRect(500, 62, 180, 28))
	clearBtn's setTitle:"清除参考图"
	clearBtn's setBezelStyle:1
	clearBtn's setTarget:me
	clearBtn's setAction:"clearRef:"
	contentView's addSubview:clearBtn
	
	set previewView to current application's NSImageView's alloc()'s initWithFrame:(current application's NSMakeRect(20, 45, 80, 80))
	previewView's setImageScaling:3
	contentView's addSubview:previewView
	
	set tipLabel to current application's NSTextField's alloc()'s initWithFrame:(current application's NSMakeRect(115, 65, 360, 42))
	tipLabel's setStringValue:("可直接按 ⌘V 粘贴剪贴板图片" & return & "或粘贴图片路径 / 点击选择文件")
	tipLabel's setBezeled:false
	tipLabel's setDrawsBackground:false
	tipLabel's setEditable:false
	tipLabel's setSelectable:false
	tipLabel's setFont:(current application's NSFont's systemFontOfSize:12)
	contentView's addSubview:tipLabel
	
	set cancelBtn to current application's NSButton's alloc()'s initWithFrame:(current application's NSMakeRect(470, 18, 100, 32))
	cancelBtn's setTitle:"取消"
	cancelBtn's setBezelStyle:1
	cancelBtn's setTarget:me
	cancelBtn's setAction:"cancel:"
	contentView's addSubview:cancelBtn
	
	set okBtn to current application's NSButton's alloc()'s initWithFrame:(current application's NSMakeRect(580, 18, 100, 32))
	okBtn's setTitle:"生成"
	okBtn's setBezelStyle:1
	okBtn's setTarget:me
	okBtn's setAction:"confirm:"
	contentView's addSubview:okBtn
end buildWindow

on chooseRef:sender
	set panel to current application's NSOpenPanel's openPanel()
	panel's setCanChooseFiles:true
	panel's setCanChooseDirectories:false
	panel's setAllowsMultipleSelection:false
	panel's setAllowedFileTypes:{"png", "jpg", "jpeg", "gif", "webp", "heic"}
	panel's setMessage:"选择参考图（可选）"
	panel's setPrompt:"选择"
	set result to panel's runModal()
	if result is 1 then
		set uList to panel's URLs() as list
		set theURL to item 1 of uList
		set p to POSIX path of (theURL as alias)
		refField's setStringValue:p
		my setPreview:p
	end if
end chooseRef:

on pasteImage:sender
	set pb to current application's NSPasteboard's generalPasteboard()
	
	-- 1) 复制的是图片文件：直接用原图路径，避免把文件图标当成图片
	try
		set objs to (pb's readObjectsForClasses:{current application's NSURL} options:(missing value)) as list
		repeat with oneURL in objs
			try
				set p to POSIX path of ((contents of oneURL) as alias)
				if (my isImagePath:p) then
					(refField's setStringValue:p)
					(my setPreview:p)
					return
				end if
			end try
		end repeat
	end try
	
	-- 2) 剪贴板里是图片内容（截图、网页图片等）：优先保存为 PNG 参考图
	set im to current application's NSImage's alloc()'s initWithPasteboard:pb
	if im is not missing value then
		set tiffData to im's TIFFRepresentation()
		set rep to current application's NSBitmapImageRep's imageRepWithData:tiffData
		set pngData to rep's representationUsingType:4 |properties|:(current application's NSDictionary's dictionary())
		set ts to do shell script "/bin/date +%Y%m%d-%H%M%S"
		set outDir to (POSIX path of (path to pictures folder)) & "HangzhaleImage"
		do shell script "/bin/mkdir -p " & quoted form of outDir
		set outPath to outDir & "/pasted-" & ts & ".png"
		pngData's writeToFile:outPath atomically:true
		refField's setStringValue:outPath
		previewView's setImage:im
		return
	end if
	
	-- 3) 确实没有图片时，才让 ⌘V 在输入框里按普通文本粘贴
	try
		set firstResponder to mainWindow's firstResponder()
		set responderClass to (firstResponder's className()) as text
		if responderClass is "NSTextView" or responderClass is "NSTextField" then
			set clipboardText to pb's stringForType:"public.utf8-plain-text"
			if clipboardText is not missing value then
				firstResponder's insertText:(clipboardText as text)
				return
			end if
		end if
	end try
	
	my showAlert_("剪贴板里没有图片", "请先复制一张图片，或复制图片文件后再按 ⌘V。")
end pasteImage:

on isImagePath:p
	set exts to {".png", ".PNG", ".jpg", ".JPG", ".jpeg", ".JPEG", ".gif", ".GIF", ".webp", ".WEBP", ".heic", ".HEIC"}
	repeat with e in exts
		if p ends with (contents of e) then return true
	end repeat
	return false
end isImagePath:

on setPreview:p
	try
		set im to current application's NSImage's alloc()'s initWithContentsOfFile:p
		if im is not missing value then previewView's setImage:im
	end try
end setPreview:

on clearRef:sender
	refField's setStringValue:""
	previewView's setImage:(missing value)
end clearRef:

on confirm:sender
	set promptText to (promptField's stringValue()) as text
	if promptText is "" then
		my showAlert_("请先填写图片要求", "参考图可以留空，但图片要求必须填写。")
		return
	end if
	set refPath to (refField's stringValue()) as text
	if refPath starts with "\"" and refPath ends with "\"" and (length of refPath) > 2 then
		set refPath to text 2 thru -2 of refPath
	end if
	current application's NSApp's stopModalWithCode:1
end confirm:

on cancel:sender
	current application's NSApp's stopModalWithCode:0
end cancel:

on showAlert_(msg, info)
	set al to current application's NSAlert's alloc()'s init()
	al's setMessageText:msg
	al's setInformativeText:info
	al's runModal()
end showAlert_

