package handler

import (
	"net/http"

	"github.com/quanttide/quanttide-auth-toolkit/packages/go/pkg/identity"
	"github.com/quanttide/quanttide-core-toolkit/packages/go/pkg/httpx"
)

// writeJSON 写 JSON 响应（含 Content-Type）并结束请求。
func writeJSON(w http.ResponseWriter, value any, status int) {
	httpx.WriteJSON(w, status, value)
}

// writeError 写一层 {"error":"<message>"} 错误体，保持既有对外形状。
func writeError(w http.ResponseWriter, message string, status int) {
	httpx.WriteJSON(w, status, map[string]string{"error": message})
}

// writeAuthError 把身份校验失败换算成对外状态码、错误码与 WWW-Authenticate 挑战头。
func writeAuthError(w http.ResponseWriter, err error) {
	status, code, _ := identity.HTTPError(err)
	if challenge := identity.WWWAuthenticate(err); challenge != "" {
		w.Header().Set("WWW-Authenticate", challenge)
	}
	writeError(w, code, status)
}

// requireUser 校验写入请求的凭据，成功后返回当前账号。
//
// 账号系统关闭（本地联调）时直接放行；启用却没装配身份云客户端时回 503，
// 身份判定不可用就不放行。
func requireUser(auth *identity.Client, authOff bool, w http.ResponseWriter, r *http.Request) (identity.User, bool) {
	if authOff {
		return identity.User{}, true
	}
	if auth == nil {
		writeError(w, "auth unavailable", http.StatusServiceUnavailable)
		return identity.User{}, false
	}
	user, err := auth.UserInfo(r.Context(), r.Header.Get("Authorization"))
	if err != nil {
		writeAuthError(w, err)
		return identity.User{}, false
	}
	return user, true
}
