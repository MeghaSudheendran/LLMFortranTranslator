Class {
	#name : 'LLMFortranTranslator',
	#superclass : 'Object',
	#instVars : [
		'apiUrl',
		'modelId',
		'systemPrompt'
	],
	#category : 'LLM-FortranTranslation',
	#package : 'LLM-FortranTranslation'
}

{ #category : 'accessing' }
LLMFortranTranslator >> apiUrl [
    ^ apiUrl ifNil: [ 'http://localhost:8000/v1/chat/completions' ]

]
