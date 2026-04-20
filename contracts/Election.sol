// SPDX-License-Identifier: MIT
pragma solidity >=0.4.21 <0.9.0;

contract Election {
    address public admin;
    mapping(address => bool) public admins;
    uint256 public adminCount;
    uint256 public adminThreshold;
    enum State {
        NotStarted,
        Started,
        CommitEnded,
        Ended
    }
    // WARNING: changing enum order shifts stored numeric values in existing deployments.
    // Existing deployments must be redeployed when upgrading this contract.
    State public electionState;
    mapping(address => bytes32) public voteCommitments;
    mapping(address => bytes32) public revealedCommitments;
    mapping(address => bool) public hasCommitted;
    uint256 public revealDeadline;
    uint256 candidateCount;
    uint256 voterCount;
    bool start;
    bool end;

    event AdminAdded(address indexed newAdmin, address indexed addedBy);
    event AdminRemoved(address indexed removedAdmin, address indexed removedBy);
    event ElectionStarted(uint256 timestamp);
    event ElectionEnded(uint256 timestamp, uint256 winnerCandidateId);
    event VoterRegistered(address indexed voter);
    event VoterVerified(address indexed voter, address indexed verifiedBy);

    constructor() public {
        // Initilizing default values
        admin = msg.sender;
        admins[msg.sender] = true;
        adminCount = 1;
        adminThreshold = 1;
        electionState = State.NotStarted;
        candidateCount = 0;
        voterCount = 0;
        start = false;
        end = false;
    }

    function getAdmin() public view returns (address) {
        // Returns account address used to deploy contract (i.e. admin)
        return admin;
    }

    modifier onlyAdmin() {
        // Modifier for only admin access
        require(msg.sender == admin || admins[msg.sender], "Not authorized admin");
        _;
    }

    modifier onlyAdminRole() {
        require(admins[msg.sender], "Not an admin");
        _;
    }

    function addAdmin(address _newAdmin) public onlyAdminRole {
        require(_newAdmin != address(0), "Invalid admin address");
        require(!admins[_newAdmin], "Already an admin");
        require(electionState == State.NotStarted, "Cannot change admins during election");

        admins[_newAdmin] = true;
        adminCount += 1;
        emit AdminAdded(_newAdmin, msg.sender);
    }

    function removeAdmin(address _admin) public onlyAdminRole {
        require(_admin != address(0), "Invalid admin address");
        require(admins[_admin], "Address is not an admin");
        require(adminCount > 1, "Cannot remove last admin");
        require(electionState == State.NotStarted, "Cannot change admins during election");

        admins[_admin] = false;
        adminCount -= 1;
        emit AdminRemoved(_admin, msg.sender);
    }

    // Modeling a candidate
    struct Candidate {
        uint256 candidateId;
        string header; // short display label (max 50 chars suggested)
        /// @notice ipfsCid stores the IPFS CIDv1 of candidate metadata JSON
        string ipfsCid;
        string slogan;
        uint256 voteCount;
    }
    mapping(uint256 => Candidate) public candidateDetails;

    event CandidateAdded(uint256 indexed candidateId, string name, string ipfsCid);

    // Adding new candidates
    function addCandidate(string memory _header, string memory _slogan, string memory _ipfsCid)
        public
        // Only admin can add
        onlyAdmin
    {
        require(electionState == State.NotStarted, "Cannot add candidates after election started");
        require(bytes(_ipfsCid).length > 0 && bytes(_ipfsCid).length <= 64, "Invalid IPFS CID");

        Candidate memory newCandidate =
            Candidate({
                candidateId: candidateCount,
                header: _header,
                ipfsCid: _ipfsCid,
                slogan: _slogan,
                voteCount: 0
            });
        candidateDetails[candidateCount] = newCandidate;
        emit CandidateAdded(candidateCount, _header, _ipfsCid);
        candidateCount += 1;
    }

    // Modeling a Election Details
    struct ElectionDetails {
        string adminName;
        string adminEmail;
        string adminTitle;
        string electionTitle;
        string organizationTitle;
    }
    ElectionDetails electionDetails;

    function setElectionDetails(
        string memory _adminName,
        string memory _adminEmail,
        string memory _adminTitle,
        string memory _electionTitle,
        string memory _organizationTitle
    )
        public
        // Only admin can add
        onlyAdmin
    {
        electionDetails = ElectionDetails(
            _adminName,
            _adminEmail,
            _adminTitle,
            _electionTitle,
            _organizationTitle
        );
        start = true;
        end = false;
        electionState = State.Started;
        emit ElectionStarted(block.timestamp);
    }

    event VoteCommitted(address indexed voter);
    event VoteRevealed(address indexed voter, uint256 indexed candidateId);
    event CommitPhaseEnded(uint256 revealDeadline);

    function endCommitPhase() public onlyAdmin {
        require(electionState == State.Started, "Commit phase must be active");
        electionState = State.CommitEnded;
        revealDeadline = block.timestamp + 3 days;
        emit CommitPhaseEnded(revealDeadline);
    }

    function commitVote(bytes32 _commitment) external {
        require(electionState == State.Started, "Commit phase is not open");
        require(voterDetails[msg.sender].isVerified == true, "Voter is not verified");
        require(!hasCommitted[msg.sender], "Already committed");
        require(voterDetails[msg.sender].hasVoted == false, "Already revealed/voted");
        require(_commitment != bytes32(0), "Invalid commitment");

        voteCommitments[msg.sender] = _commitment;
        hasCommitted[msg.sender] = true;
        emit VoteCommitted(msg.sender);
    }

    function revealVote(uint256 _candidateId, bytes32 _secret) external {
        require(electionState == State.CommitEnded, "Reveal phase is not open");
        require(hasCommitted[msg.sender], "No commitment found");
        require(voterDetails[msg.sender].hasVoted == false, "Already revealed/voted");
        require(_candidateId < candidateCount, "Invalid candidate");
        require(
            keccak256(abi.encodePacked(_candidateId, _secret)) == voteCommitments[msg.sender],
            "Invalid reveal: commitment mismatch"
        );

        // Secret must be large enough to prevent brute-force over the small candidateId space.
        voterDetails[msg.sender].hasVoted = true;
        candidateDetails[_candidateId].voteCount += 1;
        revealedCommitments[msg.sender] = voteCommitments[msg.sender];
        delete voteCommitments[msg.sender];

        emit VoteRevealed(msg.sender, _candidateId);
    }

    /// @notice Verify the integrity of a revealed vote for the calling voter.
    function verifyVoteIntegrity(uint256 _candidateId, bytes32 _secret)
        external
        view
        returns (bool valid)
    {
        require(voterDetails[msg.sender].hasVoted == true, "Vote not revealed");

        bytes32 stored = revealedCommitments[msg.sender];
        if (stored == bytes32(0)) {
            stored = voteCommitments[msg.sender];
        }

        bytes32 expected = keccak256(abi.encodePacked(_candidateId, _secret));
        return (stored == expected);
    }

    // Get Elections details
    function getElectionDetails()
    public
    view
    returns(string memory adminName, 
    string memory adminEmail, 
    string memory adminTitle, 
    string memory electionTitle, 
    string memory organizationTitle){
        return(electionDetails.adminName, 
        electionDetails.adminEmail, 
        electionDetails.adminTitle, 
        electionDetails.electionTitle, 
        electionDetails.organizationTitle);
    }

    // Get candidates count
    function getTotalCandidate() public view returns (uint256) {
        // Returns total number of candidates
        return candidateCount;
    }

    // Get voters count
    function getTotalVoter() public view returns (uint256) {
        // Returns total number of voters
        return voterCount;
    }

    /// @notice Returns the stored commitment and participation status for a voter.
    function getVoteReceipt(address _voter)
        external
        view
        returns (bytes32 commitment, bool participated)
    {
        return (voteCommitments[_voter], hasCommitted[_voter]);
    }

    /// @notice Returns a hash over the current vote counts for all candidates.
    function getTallyHash() external view returns (bytes32) {
        bytes memory encoded;
        for (uint256 i = 0; i < candidateCount; i++) {
            encoded = abi.encodePacked(encoded, candidateDetails[i].voteCount);
        }
        return keccak256(encoded);
    }

    // Modeling a voter
    struct Voter {
        address voterAddress;
        string name;
        string phone;
        string ipfsCid;
        bool isVerified;
        bool hasVoted;
        bool isRegistered;
    }
    address[] public voters; // Array of address to store address of voters
    mapping(address => Voter) public voterDetails;

    // Request to be added as voter
    function registerAsVoter(string memory _name, string memory _phone, string memory _ipfsCid) public {
        require(!voterDetails[msg.sender].isRegistered, "Already registered");
        require(bytes(_ipfsCid).length > 0 && bytes(_ipfsCid).length <= 64, "Invalid IPFS CID");

        Voter memory newVoter =
            Voter({
                voterAddress: msg.sender,
                name: _name,
                phone: _phone,
                ipfsCid: _ipfsCid,
                hasVoted: false,
                isVerified: false,
                isRegistered: true
            });
        voterDetails[msg.sender] = newVoter;
        voters.push(msg.sender);
        voterCount += 1;
        emit VoterRegistered(msg.sender);
    }

    // Verify voter
    function verifyVoter(bool _verifedStatus, address voterAddress)
        public
        // Only admin can verify
        onlyAdmin
    {
        voterDetails[voterAddress].isVerified = _verifedStatus;
        emit VoterVerified(voterAddress, msg.sender);
    }

    // Vote
    /// @dev Deprecated in v2. Use commitVote() and revealVote() instead.
    function vote(uint256 /* candidateId */) public pure {
        revert("vote() is deprecated. Use commitVote() and revealVote() instead.");
    }

    // End election
    function endElection() public onlyAdmin {
        // Compute winner
        uint256 winnerId = 0;
        uint256 maxVotes = 0;
        bool tie = false;
        for (uint256 i = 0; i < candidateCount; i++) {
            if (candidateDetails[i].voteCount > maxVotes) {
                maxVotes = candidateDetails[i].voteCount;
                winnerId = i;
                tie = false;
            } else if (candidateDetails[i].voteCount == maxVotes) {
                tie = true;
            }
        }
        if (tie) winnerId = 0;

        end = true;
        start = false;
        electionState = State.Ended;
        emit ElectionEnded(block.timestamp, winnerId);
    }

    // Get election start and end values
    function getStart() public view returns (bool) {
        return start;
    }

    function getEnd() public view returns (bool) {
        return end;
    }
}
