-- Opens DOC.docx in Word, writes its text to TEXT and, if PDF is not "-",
-- the document as PDF, and closes it without saving. Used by batch.dart.
--
--   osascript word_export.applescript DOC.docx TEXT PDF|-
--
-- Works only on the document it opened. A file that Word cannot read ends
-- with an error.
on run argv
	set docPath to item 1 of argv
	set textPath to item 2 of argv
	set pdfPath to item 3 of argv
	with timeout of 170 seconds
		tell application "Microsoft Word"
			set countBefore to count of documents
			open (POSIX file docPath)
			if (count of documents) is not countBefore + 1 then error "Word did not open the document"
			set d to active document
			-- never touch a document that someone else opened meanwhile
			if docPath does not end with ("/" & (name of d)) then error "another document is in front"
			try
				set t to content of text object of d
				if pdfPath is not "-" then save as d file name pdfPath file format format PDF
			on error message
				close d saving no
				error message
			end try
			close d saving no
		end tell
	end timeout
	set f to open for access (POSIX file textPath) with write permission
	set eof f to 0
	write t to f as «class utf8»
	close access f
end run
