--!strict

return function(folder: Folder, name: string): RemoteEvent
	local remote = folder:FindFirstChild(name)
	assert(remote and remote:IsA("RemoteEvent"), `Expected RemoteEvent {folder:GetFullName()}.{name}`)
	return remote
end
