file='Game/Ink.swift'
s=File.read(file)
s=s.sub(/let icon=UIImage\(systemName:name,withConfiguration:UIImage\.SymbolConfiguration\(pointSize:52,weight:\.bold\)\)\?\.cgImage/, <<~'CODE')
let config=UIImage.SymbolConfiguration(pointSize:52,weight:.bold)
let image=UIImage(systemName:name,withConfiguration:config)
let icon=image.flatMap { src in
    UIGraphicsImageRenderer(size:src.size).image { _ in
        src.withTintColor(.white,renderingMode:.alwaysOriginal).draw(at:.zero)
    }.cgImage
}
CODE
File.write(file,s)
file='Game/Battle.swift'
s=File.read(file)
s=s.sub('let ledge=ledges[(i/3+1)%ledges.count]', 'let ledge=ledges[(i/3*2+1)%ledges.count]')
s=s.sub('guard screen == .field && swing<0.17 && cleared==0 else {return}', 'guard screen == .field && (skill >= 0 ? swing<0.26:swing<0.17) && cleared==0 else {return}')
File.write(file,s)
file='Game/Game.swift'
s=File.read(file)
s=s.sub('let old=b.screen,oldHP=p.maxHP', "if b.screen == .field && b.cleared>0 {return}\n        let old=b.screen,oldHP=p.maxHP")
File.write(file,s)
