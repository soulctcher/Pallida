// SPDX-License-Identifier: MPL-2.0

package main

import (
	"fmt"
	"os"
	"path/filepath"
	"syscall"
)

// The AppLoad directory is one replaceable unit. Only the profile is bound
// writable inside the browser. Never fall back to an outdated split runtime.
func prepareTablet(exe, data string, uid, gid int) (string, error) {
	root := filepath.Join(filepath.Dir(filepath.Dir(exe)), "runtime")
	for _, name := range []string{
		"pallida/pallida", "pallida/pallida-bin", "pallida/browser/application.ini",
		"pallida/pallida.cfg", "versions.json",
	} {
		info, err := os.Lstat(filepath.Join(root, name))
		if err != nil || !info.Mode().IsRegular() || info.Size() == 0 {
			return "", fmt.Errorf("incomplete runtime at %s", name)
		}
	}
	if err := os.MkdirAll(filepath.Dir(data), 0700); err != nil {
		return "", err
	}
	if err := privateDirectory(data, os.Getuid(), os.Getgid()); err != nil {
		return "", err
	}
	if err := privateDirectory(filepath.Join(data, "profile"), uid, gid); err != nil {
		return "", err
	}
	return root, nil
}

func privateDirectory(path string, uid, gid int) error {
	err := os.Mkdir(path, 0700)
	created := err == nil
	if !created && !os.IsExist(err) {
		return err
	}
	dir, err := os.OpenFile(path, os.O_RDONLY|syscall.O_DIRECTORY|syscall.O_NOFOLLOW, 0)
	if err != nil {
		return err
	}
	defer dir.Close()
	if created {
		if err := dir.Chown(uid, gid); err != nil {
			os.Remove(path) // Empty directory created above.
			return err
		}
	}
	var st syscall.Stat_t
	if err := syscall.Fstat(int(dir.Fd()), &st); err != nil {
		return err
	}
	if int(st.Uid) != uid || int(st.Gid) != gid {
		return fmt.Errorf("unexpected owner of %s", path)
	}
	if st.Mode&07777 != 0700 {
		return dir.Chmod(0700)
	}
	return nil
}
