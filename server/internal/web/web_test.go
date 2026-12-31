package web

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"testing"

	"fujif1/internal/library"
)

func TestLibraryOverHTTP(t *testing.T) {
	lib, err := library.Open(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	srv := httptest.NewServer(Handler(lib, ""))
	defer srv.Close()
	call := func(method, path, key string, body []byte, into any) int {
		req, _ := http.NewRequest(method, srv.URL+path, bytes.NewReader(body))
		if key != "" {
			req.Header.Set("X-F1-Key", key)
		}
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		defer resp.Body.Close()
		if into != nil {
			json.NewDecoder(resp.Body).Decode(into)
		}
		return resp.StatusCode
	}
	var list []struct {
		Num     int
		Name    string
		Metres  int
		BuiltIn bool
	}
	if code := call("GET", "/api/tracks", "", nil, &list); code != 200 || len(list) != 3 || list[0].Name != "BAUD BOWL" || !list[0].BuiltIn {
		t.Fatalf("the list: %d %+v", code, list)
	}
	var src struct {
		Name   string
		Points []struct{ X, Y float64 }
	}
	if code := call("GET", "/api/tracks/1", "", nil, &src); code != 200 || len(src.Points) != 13 {
		t.Fatalf("circuit 1: %d %+v", code, src)
	}
	data, _ := os.ReadFile("../../tracks/baud-bowl.json")
	var made struct {
		Num int
		Key string
	}
	if code := call("POST", "/api/tracks", "", data, &made); code != 201 || made.Num != library.First || made.Key == "" {
		t.Fatalf("publish: %d %+v", code, made)
	}
	var bad struct{ Error string }
	if code := call("POST", "/api/tracks", "", []byte(`{"name":"X","points":[]}`), &bad); code != 422 || bad.Error == "" {
		t.Errorf("a circuit of no points: %d %+v", code, bad)
	}
	if code := call("PUT", "/api/tracks/100", "nope", data, nil); code != 403 {
		t.Errorf("a wrong key: %d", code)
	}
	if code := call("PUT", "/api/tracks/1", made.Key, data, nil); code != 403 {
		t.Errorf("changing circuit 1: %d", code)
	}
	if code := call("PUT", "/api/tracks/100", made.Key, data, nil); code != 200 {
		t.Errorf("the right key: %d", code)
	}
	if code := call("GET", "/api/tracks/555", "", nil, nil); code != 404 {
		t.Errorf("a circuit that is not there: %d", code)
	}
	if code := call("POST", "/api/tracks", "", make([]byte, MaxBody+1), nil); code != 413 {
		t.Errorf("too large a file: %d", code)
	}
	resp, err := http.Get(srv.URL + "/")
	if err != nil || resp.StatusCode != 200 {
		t.Fatalf("the page: %v", err)
	}
	resp.Body.Close()
	// too many changes in a minute are turned away
	turned := false
	for n := 0; n < 20; n++ {
		if call("PUT", "/api/tracks/100", made.Key, data, nil) == 429 {
			turned = true
		}
	}
	if !turned {
		t.Error("twenty changes in a minute were all taken")
	}
}
