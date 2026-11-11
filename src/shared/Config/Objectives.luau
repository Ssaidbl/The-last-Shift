--!strict

-- The five modular objectives of GDD v1.2 section 4. Three are selected per run.
export type ObjectiveId = "RestorePower" | "RecoverTape" | "CalibrateSensors" | "SecureSample" | "ReleaseExtraction"

export type ObjectiveDefinition = {
	id: ObjectiveId,
	name: string,
	description: string,
}

local definitions: { ObjectiveDefinition } = {
	{
		id = "RestorePower",
		name = "Restaurar suministro",
		description = "Encuentra dos fusibles y actívalos en dos paneles.",
	},
	{
		id = "RecoverTape",
		name = "Recuperar cinta de registro",
		description = "Localiza la cinta y extrae la grabación.",
	},
	{
		id = "CalibrateSensors",
		name = "Calibrar sensores",
		description = "Alinea los tres sensores en el orden que muestra el terminal del vestíbulo.",
	},
	{
		id = "SecureSample",
		name = "Asegurar muestra",
		description = "Localiza el contenedor y llévalo a la esclusa del vestíbulo. Quien lo lleva avanza más lento.",
	},
	{
		id = "ReleaseExtraction",
		name = "Liberar extracción",
		description = "Activa las dos palancas de la cámara de contención dentro del mismo intervalo.",
	},
}

local byId: { [string]: ObjectiveDefinition } = {}
local ids: { ObjectiveId } = {}
for _, definition in definitions do
	table.freeze(definition)
	byId[definition.id] = definition
	table.insert(ids, definition.id)
end

return table.freeze({
	List = table.freeze(definitions),
	Ids = table.freeze(ids),
	ById = table.freeze(byId),
})
