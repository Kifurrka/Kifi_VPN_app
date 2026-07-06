//go:build !android

package vkturnproxy

func vkAuthProfile() Profile {
	return getRandomProfile()
}
