require 'fiddle/import'
module SystemAudio
  extend Fiddle::Importer
  dlload '/System/Library/Frameworks/CoreMIDI.framework/CoreMIDI', '/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation', '/System/Library/Frameworks/CoreAudio.framework/CoreAudio'
  extern 'unsigned long MIDIGetNumberOfSources()'
  extern 'unsigned long MIDIGetNumberOfDestinations()'
  extern 'unsigned int MIDIGetSource(unsigned long)'
  extern 'unsigned int MIDIGetDestination(unsigned long)'
  extern 'int MIDIObjectGetStringProperty(unsigned int, void *, void *)'
  extern 'int CFStringGetCString(void *,void *,long,unsigned int)'
  extern 'void CFRelease(void *)'
  extern 'int AudioObjectGetPropertyData(unsigned int, void *, unsigned int, void *,void *,void *)'
  def self.read_string(out)
    addr = out.unpack1("J")
    return "?" if addr.zero?
    buf = "\0" * 512
    CFStringGetCString(addr,buf,512,0x08000100)
    CFRelease(addr)
    buf.unpack1("Z*").force_encoding("UTF-8")
  end
  def self.property(id,prop,scope="glob")
    sz=[prop=="dev#" || prop=="stm#" ? 4096 : prop=="lnam" ? 8 : 4].pack("L")
    b="\0"*4096
    status=AudioObjectGetPropertyData(id,[prop.reverse,scope.reverse,0].pack("a4a4L"),0,nil,sz,b)
    raise "#{prop} error #{status}" unless status.zero?
    b.byteslice(0,sz.unpack1('L'))
  end
end
s=SystemAudio
s.MIDIGetNumberOfSources()
key=Fiddle::Pointer.new(Fiddle::Handle::DEFAULT['kMIDIPropertyDisplayName'])[0,8].unpack1("J")
['Source','Destination'].each do |kind|
  n=s.send("MIDIGetNumberOf#{kind}s")
  puts "#{kind}s #{n}"
  n.times do |idx|
    id=s.send("MIDIGet#{kind}",idx)
    buf=[0].pack('J')
    err=s.MIDIObjectGetStringProperty(id,key,buf); warn "error #{err}" unless err.zero?
    puts "MIDI #{kind} #{id} #{s.read_string(buf)}"
  end
end
default=s.property(1,"dOut").unpack1('L')
s.property(1,"dev#").unpack("L*").each do |id|
  next if s.property(id,"stm#","outp").empty?
  puts "CoreAudio #{id} #{s.read_string(s.property(id,'lnam'))} #{id==default ? '(default)' : ''}"
end
