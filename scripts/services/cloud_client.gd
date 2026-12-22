extends Node
var url=""
var available=false
var token=""
var done:Callable
var tasks=[]
var run=0
const STAGES=["request","firebase_token","firebase_keys","firebase_lookup","d1_realm","d1_session"]
var failure_stage=""
var http_status=0
func configure(endpoint:String,callback:Callable):
	done=callback
	# No default backend. Only an explicit HTTPS origin can be built in.
	available=endpoint.begins_with("https://") and endpoint.ends_with("/v1/") and not "@" in endpoint
	if available:url=endpoint
func cancel():
	token=""
	run+=1
	for request in tasks:
		request.cancel_request()
		request.queue_free()
	tasks.clear()
func numbers(v):
	if v is float and is_finite(v) and v==floor(v) and absf(v)<9007199254740992.0:return int(v)
	if v is Array:
		for j in v.size():v[j]=numbers(v[j])
	if v is Dictionary:
		for k in v:v[k]=numbers(v[k])
	return v
func send(path:String,data:Dictionary):
	if not available or token=="" or path not in ["session","delete","sync","reserve","cancel","quota","purchase","spend","merge","progress","daily"]:return false
	return _request(path,data)

func test_units(callback:Callable):
	if not available:return false
	return _request("test-ads",{},callback)

func check_policy(callback:Callable):
	if not available:return false
	return _request("ad-policy",{},callback)

func deletion_status(receipt:String,callback:Callable):
	if not available or receipt.length()!=64 or not receipt.is_valid_hex_number(false):return false
	return _request("delete-status",{"receipt":receipt},callback)

func _request(path:String,data:Dictionary,callback=done):
	var r=HTTPRequest.new()
	r.timeout=60 if path=="delete" else 24 if path=="session" else 12
	r.max_redirects=0
	r.body_size_limit=262144
	add_child(r)
	tasks.append(r)
	var captured=run
	var completed=func(result,code,_headers,body):
		tasks.erase(r)
		r.queue_free()
		if captured!=run:return
		var obj=JSON.new()
		var parsed=result==HTTPRequest.RESULT_SUCCESS and obj.parse(body.get_string_from_utf8())==OK and obj.data is Dictionary
		var ok=parsed and code==200
		if path=="session":
			http_status=code if code>=100 and code<=599 else 0
			failure_stage="http" if result!=HTTPRequest.RESULT_SUCCESS else "session"
			if ok:failure_stage=""
			elif parsed and obj.data.get("stage") in STAGES:failure_stage=obj.data.stage
		callback.call(path,ok,numbers(obj.data) if ok else {})
	r.request_completed.connect(completed,CONNECT_ONE_SHOT)
	# Never include age, local identifiers or a bearer in a guest policy lookup.
	var headers=PackedStringArray(["X-PF-Platform: "+OS.get_name().to_lower(),"X-PF-Version: "+OS.get_version().replace("\n","").replace("\r","")])
	var guest=path=="test-ads" or (path=="ad-policy" and token.is_empty())
	if not guest:headers.append("Content-Type: application/json")
	if not guest and path!="delete-status":headers.append("Authorization: Bearer "+token)
	var result=r.request(url+path,headers) if guest else r.request(url+path,headers,HTTPClient.METHOD_POST,JSON.stringify(data))
	if result!=OK:
		completed.call(-1,0,[],[])
		return false
	return true
