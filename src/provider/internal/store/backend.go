package store

import (
	"bytes"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"

	"github.com/aliyun/aliyun-oss-go-sdk/oss"
)

// backend 只做两件事：整集合读、整集合写。
// 生产用 ossBackend，本地与 CI 用 fileBackend——两个驱动一起写完（见案例集《provider 初始化》）。
type backend interface {
	// load 读一个集合；exists=false 表示集合还没有数据。
	load(name string) (data []byte, exists bool, err error)
	save(name string, data []byte) error
}

// fileBackend 把每个集合存成 {dir}/{name}.json。
type fileBackend struct {
	dir string
}

func newFileBackend(dir string) *fileBackend {
	if dir == "" {
		dir = "data"
	}
	return &fileBackend{dir: dir}
}

func (f *fileBackend) path(name string) string {
	return filepath.Join(f.dir, name+".json")
}

func (f *fileBackend) load(name string) ([]byte, bool, error) {
	data, err := os.ReadFile(f.path(name))
	if err != nil {
		if os.IsNotExist(err) {
			return nil, false, nil
		}
		return nil, false, err
	}
	return data, true, nil
}

func (f *fileBackend) save(name string, data []byte) error {
	if err := os.MkdirAll(f.dir, 0o755); err != nil {
		return fmt.Errorf("store: mkdir %s: %w", f.dir, err)
	}
	return os.WriteFile(f.path(name), data, 0o644)
}

// ossBackend 把每个集合存成桶里的 {key}/{name}.json。
type ossBackend struct {
	bucket *oss.Bucket
	key    string
}

// newOSSBackend 按组织统一前缀 QTCLOUD_OSS_* 取凭证与接入点。
// 缺凭证或桶名直接报错，不给空默认、不降级到 file——线上降级等于静默丢数据。
func newOSSBackend(bucketName, key string) (*ossBackend, error) {
	if bucketName == "" {
		return nil, fmt.Errorf("store: oss 驱动缺桶名")
	}
	accessKeyID := os.Getenv("QTCLOUD_OSS_ACCESS_KEY_ID")
	accessKeySecret := os.Getenv("QTCLOUD_OSS_ACCESS_KEY_SECRET")
	if accessKeyID == "" || accessKeySecret == "" {
		return nil, fmt.Errorf("store: oss 驱动缺凭证（QTCLOUD_OSS_ACCESS_KEY_ID / QTCLOUD_OSS_ACCESS_KEY_SECRET）")
	}
	endpoint := strings.TrimPrefix(strings.TrimPrefix(os.Getenv("QTCLOUD_OSS_ENDPOINT"), "https://"), "http://")
	if endpoint == "" {
		endpoint = "oss-cn-hangzhou.aliyuncs.com"
	}
	client, err := oss.New(endpoint, accessKeyID, accessKeySecret)
	if err != nil {
		return nil, fmt.Errorf("store: oss client: %w", err)
	}
	bucket, err := client.Bucket(bucketName)
	if err != nil {
		return nil, fmt.Errorf("store: oss bucket %s: %w", bucketName, err)
	}
	return &ossBackend{bucket: bucket, key: strings.Trim(key, "/")}, nil
}

func (o *ossBackend) objectKey(name string) string {
	file := name + ".json"
	if o.key == "" {
		return file
	}
	return o.key + "/" + file
}

func (o *ossBackend) load(name string) ([]byte, bool, error) {
	body, err := o.bucket.GetObject(o.objectKey(name))
	if err != nil {
		if svcErr, ok := err.(oss.ServiceError); ok && svcErr.StatusCode == 404 {
			return nil, false, nil
		}
		return nil, false, err
	}
	defer func() { _ = body.Close() }()
	data, err := io.ReadAll(body)
	if err != nil {
		return nil, false, err
	}
	return data, true, nil
}

func (o *ossBackend) save(name string, data []byte) error {
	return o.bucket.PutObject(o.objectKey(name), bytes.NewReader(data))
}
