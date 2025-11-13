Class {
	#name : 'LLMFortranTranslator',
	#superclass : 'Object',
	#instVars : [
		'apiUrl',
		'modelId',
		'systemPrompt',
		'temperature',
		'maxToken'
	],
	#category : 'LLM-FortranTranslation',
	#package : 'LLM-FortranTranslation'
}

{ #category : 'accessing' }
LLMFortranTranslator >> apiUrl [
    ^ apiUrl ifNil: [ 'http://localhost:8000/v1/chat/completions' ]

]

{ #category : 'accessing' }
LLMFortranTranslator >> apiUrl: anObject [

	apiUrl := anObject
]

{ #category : 'inference' }
LLMFortranTranslator >> extractCodeFromResponse: responseString [
	"Extract code from markdown code blocks or remove explanatory text"

	| start end afterFirstBackticks codeBlock |
	
	start := responseString indexOfSubCollection: '```' startingAt: 1.
	start = 0 ifTrue: [ ^ responseString ].

	afterFirstBackticks := (responseString
		                        copyFrom: start
		                        to: responseString size) copyAfter:
		                       Character lf.

	end := afterFirstBackticks indexOfSubCollection: '```' startingAt: 1.

	codeBlock := (end > 0
		              ifTrue: [ afterFirstBackticks copyFrom: 1 to: end - 1 ]
		              ifFalse: [ afterFirstBackticks ]) trimBoth.

	^ codeBlock
]

{ #category : 'initialization' }
LLMFortranTranslator >> initialize [ 
	super initialize .
	self temperature:1.
	self maxToken: 2048
]

{ #category : 'accessing' }
LLMFortranTranslator >> maxToken [

	^ maxToken
]

{ #category : 'accessing' }
LLMFortranTranslator >> maxToken: anObject [

	maxToken := anObject
]

{ #category : 'accessing' }
LLMFortranTranslator >> modelId [

	^ modelId
]

{ #category : 'accessing' }
LLMFortranTranslator >> modelId: anObject [

	modelId := anObject
]

{ #category : 'process_csv' }
LLMFortranTranslator >> processCsv: inputCsvPath outputCsvPath: outputCsvPath [

	| csvReader rows headerRow updatedRows cleanHeaderRow |
	
	csvReader := NeoCSVReader on: inputCsvPath asFileReference readStream.
	csvReader
		addField;
		"legacy_code"addField. "mistral_translated_code"

	rows := csvReader upToEnd.
	headerRow := rows first.
	cleanHeaderRow := { 'legacy_code'. 'mistral_translated_code' }.
	updatedRows := OrderedCollection with: cleanHeaderRow.

	"Process each data row"
	rows allButFirst doWithIndex: [ :row :index |
			| originalCode newTranslatedCode updatedRow |
			originalCode := row first. "legacy_code"
			newTranslatedCode := self translateFortran: originalCode.

			"Update the translated_code field with LLM response"
			updatedRow := {
				              row first.
				              newTranslatedCode }.
			updatedRows add: updatedRow.

			"Add delay to avoid overwhelming the API"
			(Delay forMilliseconds: 1000) wait "1 second delay" ].

	self writeCsv: updatedRows toFile: outputCsvPath.

	^ updatedRows
]

{ #category : 'accessing' }
LLMFortranTranslator >> systemPrompt [

	^ systemPrompt ifNil: [
			  'You are given Fortran 77 code that may contain ESOPE extensions.
ESOPE is an extension of Fortran designed for structured memory management, based on the concept of segments (SEGMENT, SEGINI, SEGACT, SEGDES, SEGSUP, SEGADJ, etc.) and pointers (POINTEUR).
The goal is to translate this legacy ESOPE-Fortran code into modern Fortran (Fortran 2008).
SEGMENT → TYPE (Derived Type)
POINTEUR → POINTER (Standard Fortran Attribute)
segini / segadj → Modern segini / segadj subroutines that explicitly pass dimensioning variables.
segini, <p_var> → call segini(<p_var>, <dim_vars...>)
segact / segdes → These are obsolete and will be removed, as modern Fortran handles memory swapping.
You must follow the strict translation rules and patterns demonstrated in the examples below.
Translation Rules
1. Module and Procedure Structure
Module Creation: A standalone SUBROUTINE or FUNCTION (e.g., subroutine newbk) must be converted into a MODULE(e.g., module newbk_mod).
Contains: The original procedure must be placed inside the CONTAINS section of the new module.
Implicit Typing: IMPLICIT NONE must be enforced in all modules and procedures.
2. Declarations and Dependencies
external to use: An external <name> declaration (and its associated type declaration, e.g., integer fndbk) must be replaced with a USE statement (e.g., use :: fndbk_mod).
POINTEUR:
pointeur lib.PSTR → type(str), pointer :: lib
pointeur <var>.<seg> → type(<seg>), pointer :: <var>
INTENT: All procedure arguments must be given an INTENT attribute (e.g., intent(in), intent(out), intent(inout)).
For POINTEUR arguments that are initialized or modified, intent(inout) is appropriate.
Includes:
#include "PSTR.inc" → ! [ooo] empty #include PSTR.inc
#include "tlib.seg" → Keep the include comments, but add local declarations for the segment''s members (e.g., integer :: brcnt, integer :: urcnt).
3. ESOPE Command and Syntax Translation
Pointer Access: Convert ESOPE dot-notation to standard Fortran percent-notation.
lb.bref → lb % bref
Array Sizing: Convert ESOPE slash-notation to the SIZE intrinsic.
lb.bref(/1) → size(lb % bref, 1)
mypnt Function: Convert the generic mypnt call to a typed pointer assignment (=>) using the specific function for that type.
lb = mypnt(lib,1) → lb => tlib_mypnt(lib, 1)
ur = mypnt(lib, lb.uref(iur)) → ur => user_mypnt(lib, lb % uref(iur))
Memory Allocation (segini): The segini macro must be translated to a subroutine call that explicitly passes the segment''s dimensioning variables.
segini, ur → call segini(ur, ubbcnt)
Memory Resizing (segadj): The segadj macro must also be translated to a call passing the new dimensioning variables.
segadj, ur → call segadj(ur, ubbcnt)
segadj, lb → call segadj(lb, brcnt, urcnt)
4. Obsolete and Unused Code
Obsolete Macros: All obsolete memory/state management macros must be commented out and tagged ! [ooo].obsolete:. This includes:
call oooeta(...)
call actstr(...)
segact ...
segdes ...
call desstr(...)
Unused Variables: If an ESOPE bookkeeping variable (like libeta) becomes unused after translation, mark its declaration with ! [ooo].not-used:.

Examples:

Input (ESOPE+Fortran):
       subroutine borbk(lib, name, title)
       implicit none

#include "PSTR.inc"

#include "tlib.seg"
#include "user.seg"

c arguments
       pointeur lib.PSTR
       character *(*) name
       character *(*) title

c external functions
       external mypnt
       integer mypnt
       
       external fndbk 
       integer fndbk
       
       external fndur
       integer fndur

c local variables
       integer libeta
       
       pointeur lb.tlib
       pointeur ur.user
       
       integer ibk
       integer iur
       
       write(*,*) ''borbk: begin''

c see whether the user exists in the structure       
       iur = fndur(lib, name)
       if (iur .eq. 0) then 
         write(*,*) ''cannot find user '', name
         return
       endif 
       write(*,*) ''borbk: iur ='', iur
       
c see whether the book exists in the structure       
       ibk = fndbk(lib, title)
       if (ibk .eq. 0) then 
         write(*,*) ''cannot find book '', title
         return
       endif 
       write(*,*) ''borbk: ibk='', ibk

c activate the structure
       call oooeta(lib, libeta)
       call actstr(lib)
       
       lb = mypnt(lib,1)
       segact, lb
       brcnt = lb.bref(/1)
       urcnt = lb.uref(/1) 

c update borrowed status of the book
       if (lb.bstatu(ibk)) then
         write(*,*) ''cannot borrow an already borrowed book '', title
         return
       else
         lb.bstatu(ibk) = .true.
       endif     

c update the borrowed books by the user
       ur = mypnt(lib, lb.uref(iur))    
       segact, ur
       ubbcnt = ur.ubb(/1)
       ubbcnt = ubbcnt + 1
       segadj, ur
       ur.ubb(ubbcnt) = ibk       
       segdes, ur*MOD

       segdes,lb*MOD

c deactivate the structure if activated on entry
       if(libeta.ne.1) call desstr(lib,''MOD'') 
       write(*,*) ''borbk: end''
                    
       end 

Output (Fortran 2008):
module borbk_mod
  use :: str_mod
  use :: fndur_mod
  use :: fndbk_mod
  use :: user_mod
  use :: tlib_mod
  implicit none

contains

  subroutine borbk(lib, name, title)

    ! [ooo] empty #include PSTR.inc

    ! [ooo] #include tlib.seg
    integer :: brcnt
    integer :: urcnt
    ! [ooo] #end-include tlib.seg
    ! [ooo] #include user.seg
    integer :: ubbcnt
    ! [ooo] #end-include user.seg

    !  arguments
    type(str), pointer, intent(in) :: lib
    character(len=*), intent(in) :: name
    character(len=*), intent(in) :: title

    !  external functions

    !  local variables
    ! [ooo].not-used: integer :: libeta

    type(tlib), pointer :: lb
    type(user), pointer :: ur

    integer :: ibk
    integer :: iur

    write (*, *) ''borbk: begin''

    !  see whether the user exists in the structure       
    iur = fndur(lib, name)
    if (iur == 0) then
      write (*, *) ''cannot find user '', name
      return 
    end if
    write (*, *) ''borbk: iur ='', iur

    !  see whether the book exists in the structure       
    ibk = fndbk(lib, title)
    if (ibk == 0) then
      write (*, *) ''cannot find book '', title
      return 
    end if
    write (*, *) ''borbk: ibk='', ibk

    !  activate the structure
    ! [ooo].obsolete: call oooeta(lib,libeta)
    ! [ooo].obsolete: call actstr(lib)
    lb => tlib_mypnt(lib, 1)
    ! [ooo].obsolete: segact,lb
    brcnt = size(lb % bref, 1)
    urcnt = size(lb % uref, 1)

    !  update borrowed status of the book
    if (lb % bstatu(ibk)) then
      write (*, *) ''cannot borrow an already borrowed book '', title
      return 
    else
      lb % bstatu(ibk) = .true.
    end if

    !  update the borrowed books by the user
    ur => user_mypnt(lib, lb % uref(iur))
    ! [ooo].obsolete: segact,ur
    ubbcnt = size(ur % ubb, 1)
    ubbcnt = ubbcnt + 1
    call segadj(ur, ubbcnt)
    ur % ubb(ubbcnt) = ibk
    ! [ooo].obsolete: segdes,ur

    ! [ooo].obsolete: segdes,lb

    !  deactivate the structure if activated on entry
    ! [ooo].empty-var: if (libeta /= 1) ! [ooo].obsolete: call desstr(lib,''MOD'')
    write (*, *) ''borbk: end''
  end subroutine borbk


end module borbk_mod

' ]
]

{ #category : 'accessing' }
LLMFortranTranslator >> systemPrompt: anObject [

	systemPrompt := anObject
]

{ #category : 'accessing' }
LLMFortranTranslator >> temperature [

	^ temperature
]

{ #category : 'accessing' }
LLMFortranTranslator >> temperature: anObject [

	temperature := anObject
]

{ #category : 'inference' }
LLMFortranTranslator >> translateFortran: fortranCode [

	| payload jsonString client response data fullResponse extractedCode |
	payload := {
		           ('model' -> self modelId).
		           ('messages' -> {
			            {
				            ('role' -> 'system').
				            ('content' -> self systemPrompt) } asDictionary.
			            {
				            ('role' -> 'user').
				            ('content'
				             ->
					             ('Translate this legacy Fortran code to modern Fortran:\'
					              , fortranCode)) } asDictionary } asArray).
		           ('temperature' -> self temperature).
		           ('max_tokens' -> self maxToken) } asDictionary.

	jsonString := NeoJSONWriter toString: payload.
	client := ZnClient new
		          url: self apiUrl asZnUrl;
		          method: #POST;
		          entity:
			          (ZnEntity
				           with: jsonString
				           type: ZnMimeType applicationJson);
		          yourself.
	[
		response := client execute.
		data := NeoJSONReader fromString: response contents.
		fullResponse := (data at: 'choices') first
			                at: 'message'
			                at: 'content'.

		"Extract code from response"
		extractedCode := self extractCodeFromResponse: fullResponse.

		^ extractedCode ]
		on: Error
		do: [ :ex |
				Transcript
					nextPutAll: 'Error: ';
					nextPutAll: ex description;
					cr;
					nextPutAll: 'Response: ';
					nextPutAll:
						(response
							 ifNotNil: [ response contents ]
							 ifNil: [ 'No response' ]);
					cr.

				^ 'Error: ' , ex description ]
]

{ #category : 'process_csv' }
LLMFortranTranslator >> writeCsv: rows toFile: filePath [

	| fileStream |
	
	fileStream := filePath asFileReference writeStream.

	rows do: [ :row |
			fileStream nextPutAll: (String streamContents: [ :lineStream |
						 row doWithIndex: [ :field :index |
								 | escapedField |
								 escapedField := field asString.

								 "Escape fields containing commas, newlines, or quotes. escape chars could break the csv formatting"
								 (escapedField includesAnyOf: {
										  $,.
										  Character lf.
										  Character cr.
										  $" })
									 ifTrue: [
											 lineStream
												 nextPut: $";
												 nextPutAll: (escapedField copyReplaceAll: '"' with: '""');
												 nextPut: $" ]
									 ifFalse: [ lineStream nextPutAll: escapedField ].

								 index < row size ifTrue: [ lineStream nextPut: $, ] ] ]).
			fileStream lf ].

	fileStream close
]
