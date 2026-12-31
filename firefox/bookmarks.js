// SPDX-License-Identifier: MPL-2.0
    // Keep every operation inside our pre-existing Places folder. Verify
    // parentage in Places even for IDs previously shown to the user.
    async function inLibrary(id) {
      const seen = new Set()
      while (id && !seen.has(id)) {
        if (id === folder) return true
        seen.add(id)
        id = (await marks.fetch(id))?.parentGuid
      }
      return false
    }
    async function find(uri) {
      if (!allowed(uri)) return ""
      const candidates = []
      await marks.fetch({url:uri.spec},entry=>candidates.push(entry))
      for (const item of candidates) if (await inLibrary(item.parentGuid)) return item.guid
      return ""
    }

    async function favicon(uri) {
      // Only use local Places data. A library visit must not contact any site.
      try {
        const icon = await PlacesUtils.favicons.getFaviconForPage(uri,32)
        if (!icon || !icon.rawData?.length) return ""
        // Rasterize even vector or high-resolution source icons in the
        // browser. Never expose untrusted SVG or remote URLs to QML.
        const win = activeWindow()
        const blob = new win.Blob([new win.Uint8Array(icon.rawData)], {type:icon.mimeType})
        const image = await win.createImageBitmap(blob,{resizeWidth:32,resizeHeight:32})
        const canvas = win.document.createElementNS("http://www.w3.org/1999/xhtml","canvas")
        canvas.width=canvas.height=32
        canvas.getContext("2d").drawImage(image,0,0,32,32)
        image.close()
        const png = canvas.toDataURL("image/png")
        return png.length < 7500 ? png : ""
      } catch { return "" }
    }

    async function bookmarks({op,value,delta,fields={}}) {
      const tab=current(), uri=tab.currentURI
      if (op==="star") return {guid:await find(uri)}
      const root = await marks.fetch(folder)
      if (!root) await marks.insert({parentGuid:marks.unfiledGuid,type:marks.TYPE_FOLDER,title:"Pallida",guid:folder})
      else if (root.type!==marks.TYPE_FOLDER) return {error:"missing"}
      else if (root.title==="PaperFox") await marks.update({guid:folder,title:"Pallida"})
      if (op==="bookmark") {
        if (!allowed(uri)) return {error:"address"}
        let guid=await find(uri)
        if (tab!==current() || !tab.currentURI.equals(uri)) return {error:"changed"}
        if (!guid) guid=(await marks.insert({parentGuid:folder,index:0,url:uri.spec,title:tab.contentTitle||uri.asciiHostPort})).guid
        return {guid}
      }
      const getFolder = async id => /^[\w-]{12}$/.test(id) && await inLibrary(id) &&
        (await marks.fetch(id))?.type===marks.TYPE_FOLDER
      let here=fields.folder || folder
      if (!await getFolder(here)) return {error:"missing"}
      const create = op==="addFolder" || op==="addBookmark"
      if (op!=="bookmarks") {
        let entry=null
        if (!create) {
          if (!/^[\w-]{12}$/.test(value) || value===folder || !await inLibrary(value)) return {error:"missing"}
          entry=await marks.fetch(value)
          if (!entry) return {error:"missing"}
        }
        const isFolder = entry ? entry.type===marks.TYPE_FOLDER : op==="addFolder"
        if (op==="openBookmark") {
          if (isFolder || !entry.url) return {error:"missing"}
          const target=Services.io.newURI(entry.url.href)
          return allowed(target)?{link:target.spec}:{error:"address"}
        }
        if (op==="getBookmark") {
          const data=await PlacesUtils.promiseBookmarksTree(value)
          const location=cleanLabel((await marks.fetch(entry.parentGuid))?.title||"Pallida")
          return {edit:{guid:value,location,name:entry.title||"",address:entry.url?.href||"",parent:entry.parentGuid,
            tags:data.tags||"",folder:isFolder,count:data.children?.length||0}}
        }
        if (op==="removeBookmark" || op==="removeFolder") {
          if (isFolder!==(op==="removeFolder")) return {error:"missing"}
          if (here===value) here=entry.parentGuid
          await marks.remove(value)
        } else if (op==="moveBookmark") {
          const index=entry.index+(fields.name==="up"?-1:1)
          const children=(await PlacesUtils.promiseBookmarksTree(entry.parentGuid)).children
          if (index>=0 && index<children.length) await marks.update({guid:value,index})
        } else {
          if (isFolder!==["addFolder","editFolder"].includes(op)) return {error:"missing"}
          const parentGuid=fields.parent||entry?.parentGuid||here
          if (!await getFolder(parentGuid)) return {error:"missing"}
          const change={title:(fields.name||"").trim()}
          if (!entry || entry.parentGuid!==parentGuid) Object.assign(change,{parentGuid,index:0})
          let target, tags
          if (isFolder) {
            if (!change.title) return {error:"name"}
            for (let id=parentGuid; id!==folder; id=(await marks.fetch(id)).parentGuid)
              if (id===value) return {error:"cycle"}
          } else {
            try {target=Services.io.newURI(fields.address)} catch {return {error:"address"}}
            if (!allowed(target)) return {error:"address"}
            const duplicate=await find(target)
            if (duplicate && duplicate!==value) return {error:"duplicate"}
            change.url=target.spec
            change.title ||= target.asciiHostPort
            tags=[...new Set((fields.tags||"").split(",").map(t=>t.trim()).filter(Boolean))]
            if (tags.length>32 || tags.some(tag=>tag.length>80)) return {error:"tags"}
          }
          if (entry) await marks.update({guid:value,...change})
          else await marks.insert({type:isFolder?marks.TYPE_FOLDER:marks.TYPE_BOOKMARK,...change})
          if (target) {
            const old=PlacesUtils.tagging.getTagsForURI(target)
            const removed=old.filter(t=>!tags.includes(t))
            if (removed.length) PlacesUtils.tagging.untagURI(target,removed)
            if (tags.length) PlacesUtils.tagging.tagURI(target,tags)
          }
        }
      }
      const tree=await PlacesUtils.promiseBookmarksTree(folder)
      const nodes=[], folders=[]
      function walk(node,parent,depth) {
        const dir=node.typeCode===marks.TYPE_FOLDER
        if (!dir && !node.uri) return
        let url
        if (!dir) {
          try {url=Services.io.newURI(node.uri)} catch {return}
          if (!allowed(url)) return
        }
        const item={guid:node.guid,parent,folder:dir,title:cleanLabel(node.title||url?.asciiHostPort||"Folder"),
          tags:node.tags||"",host:dir?((node.children?.length||0)+" items"):url.asciiHostPort,
          added:node.dateAdded,url}
        if (dir) folders.push({guid:item.guid,parent,depth,title:item.title})
        if (node.guid!==folder) nodes.push(item)
        for (const child of node.children||[]) walk(child,node.guid,depth+1)
      }
      walk(tree,"",0)
      const branch=folders.find(f=>f.guid===here)||folders[0]
      const query=(fields.query||"").trim().toLocaleLowerCase()
      const list=nodes.filter(row=>query?
        [row.title,row.tags,row.url?.spec||""].some(s=>s.toLocaleLowerCase().includes(query)):row.parent===branch.guid)
      if (fields.sort==="name") list.sort((a,b)=>a.title.localeCompare(b.title))
      if (fields.sort==="newest") list.sort((a,b)=>b.added-a.added)
      const panel=pageOf(list,delta)
      panel.items=await Promise.all(panel.items.map(async ({url,added,...row})=>({
        ...row, tags:row.tags.slice(0,150),icon:url?await favicon(url):""
      })))
      // Folder choices are paged separately to bound the bridge packet.
      const choices=pageOf(folders,fields.name==="choose"?delta:0)
      return {list:{...panel,name:branch.title,folder:branch.guid,parent:branch.parent,
        folders:choices.items,folderTotal:choices.total,folderPage:choices.page},guid:await find(uri)}
    }
