// SPDX-License-Identifier: MPL-2.0

package main

import "strings"

type tabLabel struct {
	ID      string `json:"id"`
	Title   string `json:"title"`
	Private bool   `json:"private"`
}

type record struct {
	Private   bool     `json:"private,omitempty"`
	Location  string   `json:"location,omitempty"`
	Locations []string `json:"locations,omitempty"`
	Key       string   `json:"key"`
	Title     string   `json:"title"`
	Caption   string   `json:"caption"`
	State     string   `json:"state,omitempty"`
	PDF       bool     `json:"pdf,omitempty"`
	View      bool     `json:"view,omitempty"`
}
type records struct {
	Items []record `json:"items"`
	Page  int      `json:"page"`
	Total int      `json:"total"`
	More  bool     `json:"more"`
}

func (b *browser) activate(id string) error {
	if b.width > 0 {
		if err := b.call("browsingContext.activate", object{"context": id}, nil); err != nil {
			return err
		}
	}
	b.lastURL, b.star, b.zoom = "", "", 0
	b.tab = id
	if b.width > 0 {
		return b.viewport(b.width, b.height, b.scale)
	}
	return nil
}

func (b *browser) changeTab(cmd command) error {
	tabs, err := b.tabs()
	if err != nil {
		return err
	}
	index := -1
	id := cmd.Value
	if id == "" {
		id = b.tab
	}
	for i, tab := range tabs {
		if tab.Context == id {
			index = i
		}
	}
	if index < 0 {
		return browserError("library changed")
	}
	switch cmd.Op {
	case "privateTab", "normalTab":
		r, err := b.native.call(b.ctx, cmd)
		if err != nil {
			return err
		}
		if r.Tab == "" {
			return browserError("library unavailable")
		}
		id = r.Tab
	case "newTab":
		var created tabInfo
		err = b.call("browsingContext.create", object{"type": "tab", "referenceContext": b.tab, "background": false}, &created)
		if err != nil {
			return err
		}
		id = created.Context
	case "nextTab":
		id = tabs[(index+1)%len(tabs)].Context
	case "closeTab":
		if len(tabs) < 2 {
			return browserError("no other tab")
		}
		if err = b.call("browsingContext.close", object{"context": id}, nil); err != nil {
			return err
		}
		delete(b.known, id)
		if id != b.tab {
			return nil
		}
		next := index + 1
		if next == len(tabs) {
			next = index - 1
		}
		id = tabs[next].Context
	}
	b.known[id] = true
	return b.activate(id)
}

func (b *browser) describeTabs(tabs []tabInfo, msg *update) error {
	msg.Active = b.tab
	msg.Tabs = len(tabs)
	names := map[string]tabLabel{}
	var state *pageState
	if b.native != nil {
		reply, err := b.native.call(b.ctx, command{Op: "tabInfo"})
		if err != nil {
			return err
		}
		state = reply.State
		for _, item := range reply.Tabs {
			names[item.ID] = item
		}
	}
	for _, t := range tabs {
		item, ok := names[t.Context]
		if b.native != nil && !ok {
			return browserError("library changed")
		}
		item.ID = t.Context
		site, address := displayURL(t.URL)
		if item.Title == "" {
			item.Title = site
		}
		if t.URL == "about:blank" || t.URL == "about:privatebrowsing" {
			item.Title = "New Tab"
			if item.Private {
				item.Title = "Private Browsing"
			}
			site = item.Title
		}
		if strings.HasPrefix(t.URL, "file:") {
			site = "Local download"
			address = ""
		}
		msg.TabList = append(msg.TabList, item)
		if t.Context == b.tab {
			msg.Private = item.Private
			if state != nil && state.ID == t.Context {
				msg.Loading = state.Loading
			}
			if state != nil && state.ID == t.Context && state.URL == t.URL {
				if !item.Private && !state.Loading {
					msg.Timing = state.Timing
				}
				msg.Document = state.Document
				msg.Zoom = state.Zoom
				b.zoom = state.Zoom
				if state.Document != "" {
					msg.Security = state.Security
				}
			}
			msg.Site, msg.Address = site, address
		}
	}
	return nil
}
